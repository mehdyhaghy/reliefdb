class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # Case-insensitive sort key that places blank values last (replaces the legacy
  # catname() SQL function, which schema.rb cannot recreate).
  def self.blank_last_sort(column)
    "COALESCE(NULLIF(UPPER(CAST(#{column} AS TEXT)), ''), CHR(255))"
  end

  # Disable Rails 8 automatic tracking to avoid conflicts with legacy updated_by_id columns
  self.automatic_scope_inversing = false

  # Allow legacy updated_by_id columns without conflicts
  def self.dangerous_attribute_method?(name)
    return false if name.to_s == "updated_by_id"
    super
  end
end
