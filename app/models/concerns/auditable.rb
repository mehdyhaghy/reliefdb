# Records creates, updates and deletes in the histories table, in the same format as
# the legacy change history (HTML with <b> labels and <br> separators; values escaped).
module Auditable
  extend ActiveSupport::Concern

  IGNORED_FIELDS = %w[id created_at updated_at lock_version updated_by_id cond_updated_at cond_updated_by_id
                      geocoded_at geocode_source geocode_precision geocode_status].freeze
  PRIVATE_FIELDS = %w[mgt_contact mgt_phone supply_contact supply_phone other_contacts email cat_notes].freeze
  MAX_VALUE_LENGTH = 200

  included do
    after_create_commit { record_history(:created) }
    after_update_commit { record_history(:updated) }
    after_destroy_commit { record_history(:deleted) }
  end

  # Records a change made outside the edit form (e.g. a data repair task) by the given user.
  def record_change(description, user)
    record_event(description, user&.id)
  end

  private

  # One history line for an event that is not a column change (archive, trash, delete).
  def record_event(description, editor_id)
    return if editor_id.blank?
    History.create!(objtype: self.class.name, objid: id, updated_by_id: editor_id, timestamp: Time.current,
                    was_new: false, update_desc: description)
  rescue ActiveRecord::ActiveRecordError => e
    Rails.logger.warn("History not recorded for #{self.class.name} #{id}: #{e.message}")
  end

  def record_history(event)
    editor_id = Current.user&.id || (self[:updated_by_id] if has_attribute?(:updated_by_id))
    return if editor_id.blank?
    description = history_description(event)
    return if description.blank?
    History.create!(objtype: self.class.name, objid: id, updated_by_id: editor_id, timestamp: Time.current,
                    was_new: event == :created, update_desc: description)
  rescue ActiveRecord::ActiveRecordError => e
    Rails.logger.warn("History not recorded for #{self.class.name} #{id}: #{e.message}")
  end

  def history_description(event)
    return "<b>Deleted</b>" if event == :deleted
    # Stored once and shown to everyone, so the field names are always recorded in English.
    I18n.with_locale(:en) { history_lines(event) }
  end

  def history_lines(event)
    changes = previous_changes.except(*IGNORED_FIELDS)
    lines = changes.map do |field, (before, after)|
      label = ERB::Util.html_escape(self.class.human_attribute_name(field))
      if PRIVATE_FIELDS.include?(field)
        "<b>#{label}:</b> changed"
      else
        "<b>#{label}:</b> #{history_value(before)} → #{history_value(after)}"
      end
    end
    return nil if lines.empty? && event == :updated
    ([ event == :created ? "<b>Created</b>" : nil ] + lines).compact.join("<br>")
  end

  def history_value(value)
    text = value.nil? || value.to_s.strip.empty? ? "(blank)" : value.to_s.squish.truncate(MAX_VALUE_LENGTH)
    ERB::Util.html_escape(text)
  end
end
