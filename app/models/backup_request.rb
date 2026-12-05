# An admin's request for an immediate backup. The backups worker (deploy/backups/worker.py)
# claims queued requests through the database, so the web app never touches backup files.
class BackupRequest < ApplicationRecord
  KINDS = { "database" => "Database", "app" => "App folder" }.freeze
  STATUSES = %w[queued running done failed].freeze
  ACTIVE = %w[queued running].freeze

  belongs_to :requested_by, class_name: "User", optional: true

  validates :kind, inclusion: { in: KINDS.keys }
  validates :status, inclusion: { in: STATUSES }

  before_validation { self.requested_at ||= Time.current }

  scope :recent, -> { order(requested_at: :desc, id: :desc).limit(10) }
  scope :active, -> { where(status: ACTIVE) }

  def label = KINDS.fetch(kind, kind)
end
