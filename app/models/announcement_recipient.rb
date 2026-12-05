# One person an announcement goes to. The email address is kept as it was when sending started.
class AnnouncementRecipient < ApplicationRecord
  STATUSES = %w[pending sent failed skipped canceled].freeze

  belongs_to :announcement
  belongs_to :user, optional: true

  validates :status, inclusion: { in: STATUSES }

  scope :pending, -> { where(status: "pending") }
  scope :sent_since, ->(time) { where(status: "sent", sent_at: time..) }
end
