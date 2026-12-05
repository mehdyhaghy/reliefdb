# Archived records stay in the database but are hidden everywhere on the site; admins can
# list them (with_archived) and bring them back online. From the archive they can go to the
# trash, which keeps them archived and also hides them from admins; TrashPurgeJob deletes
# them for good after TRASH_DAYS. Use Model.unscoped (or the scopes below) to reach them.
module Archivable
  extend ActiveSupport::Concern

  TRASH_DAYS = 30

  included do
    default_scope { where(archived_at: nil) }
    scope :archived, -> { unscoped.where.not(archived_at: nil).where(trashed_at: nil) }
    # Live and archived records, for admins who ask for archived ones ("Show archived").
    scope :with_archived, -> { unscoped.where(trashed_at: nil) }
    scope :trashed, -> { unscoped.where.not(trashed_at: nil) }
    scope :trash_expired, ->(now = Time.current) { trashed.where(trashed_at: ..(now - TRASH_DAYS.days)) }
    belongs_to :archived_by, class_name: "User", optional: true
    belongs_to :trashed_by, class_name: "User", optional: true
  end

  def archived? = archived_at.present?
  def trashed? = trashed_at.present?

  # When the purge job deletes it for good.
  def deletes_on = trashed_at && (trashed_at + TRASH_DAYS.days).to_date

  def archive!(user)
    update_columns(archived_at: Time.current, archived_by_id: user&.id)
    log_event("Archived", user)
  end

  def bring_online!(user = nil)
    update_columns(archived_at: nil, archived_by_id: nil)
    log_event("Back online", user)
  end

  def trash!(user)
    update_columns(trashed_at: Time.current, trashed_by_id: user&.id)
    log_event("Moved to trash", user)
  end

  # Back to the archive.
  def restore_from_trash!(user)
    update_columns(trashed_at: nil, trashed_by_id: nil)
    log_event("Restored from trash", user)
  end

  # Deletes the record with its needs and availability and links for good.
  def purge!(user = nil)
    transaction do
      delete_dependents
      delete
    end
    log_event("Deleted", user || trashed_by || archived_by)
  end

  private

  def log_event(label, user)
    record_event("<b>#{label}</b>", user&.id)
  end
end
