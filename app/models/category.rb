class Category < ApplicationRecord
  include Auditable
  # Store real UTF-8 characters: decode HTML character codes and repair legacy encoding damage.
  normalizes(*TextEncodingRepair.columns_for("Category"), with: ->(value) { TextEncodingRepair.repair(value) })
  # Categories whose name contains this marker are for coordinators only.
  INTERNAL_MARKER = "internal use only".freeze
  INTERNAL_CONDITION = "LOWER(categories.name) LIKE '%#{INTERNAL_MARKER}%'".freeze

  has_and_belongs_to_many :items, -> { order("upper(name)") }

  scope :internal, -> { where(INTERNAL_CONDITION) }
  scope :public_only, -> { where.not(INTERNAL_CONDITION) }

  # Admins see every category; everyone else sees only public ones.
  def self.show_internal?(user)
    user&.priv_admin.present?
  end

  def self.visible_to(user)
    show_internal?(user) ? all : public_only
  end

  def internal?
    name.to_s.downcase.include?(INTERNAL_MARKER)
  end

  validates_presence_of :name
  validates_uniqueness_of :name

  belongs_to :updated_by_user, class_name: "User", foreign_key: "updated_by_id", optional: true

  def shelters_that_need
    Shelter.find_by_sql([ "SELECT DISTINCT upper(shelters.name), shelters.* FROM shelters, conditions, categories_items ci WHERE ci.category_id = ? AND ci.item_id = conditions.item_id AND conditions.type = 'Need' AND conditions.shelter_id = shelters.id AND shelters.archived_at IS NULL AND conditions.item_id NOT IN (SELECT id FROM items WHERE archived_at IS NOT NULL) ORDER BY upper(shelters.name)", self.id ])
  end

  def self.names_for_select
    (Category.order("name").map { |cat| [ cat.name, cat.id ] }).unshift([ "All", "All" ])
  end
end
