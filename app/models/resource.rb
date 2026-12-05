class Resource < ApplicationRecord
  belongs_to :updated_by_user, class_name: "User", foreign_key: "updated_by_id", optional: true

  # Compatibility method for legacy code that expects updated_by
  def updated_by
    updated_by_user
  end

  before_update :check_updated_by

  has_and_belongs_to_many :shelters

  def self.all_names
    [ "" ] + self.order("upper(kind), upper(name)").map { |r| r.kind + ": " + r.name }
  end
end
