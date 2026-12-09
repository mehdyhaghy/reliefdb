class Item < ApplicationRecord
  include Auditable
  include Archivable
  # Store real UTF-8 characters: decode HTML character codes and repair legacy encoding damage.
  normalizes(*TextEncodingRepair.columns_for("Item"), with: ->(value) { TextEncodingRepair.repair(value) })
  # Items whose categories are all internal-use-only (see Category::INTERNAL_MARKER).
  # Aliased so string-based join detection in legacy query builders is not triggered.
  # Starts from the few internal categories and checks each of their items for a public one, so
  # it reads a few hundred index entries; grouping every category link took 30 times longer, and
  # every visitor's list runs this several times.
  INTERNAL_ONLY_IDS_SQL = <<~SQL.squish.freeze
    SELECT DISTINCT internal_ci.item_id FROM categories internal_c
    JOIN categories_items internal_ci ON internal_ci.category_id = internal_c.id
    WHERE LOWER(internal_c.name) LIKE '%#{Category::INTERNAL_MARKER}%'
      AND NOT EXISTS (SELECT 1 FROM categories_items public_ci
                      JOIN categories public_c ON public_c.id = public_ci.category_id
                      WHERE public_ci.item_id = internal_ci.item_id
                        AND LOWER(public_c.name) NOT LIKE '%#{Category::INTERNAL_MARKER}%')
  SQL

  has_and_belongs_to_many :categories, -> { order("upper(name)") }

  scope :internal_only, -> { where("items.id IN (#{INTERNAL_ONLY_IDS_SQL})") }
  scope :public_only, -> { where("items.id NOT IN (#{INTERNAL_ONLY_IDS_SQL})") }

  # Coordination metadata stored as items (affiliations, UN clusters, command units,
  # programs). Shown to coordinators; hidden from visitors' item filters.
  COORDINATION_PREFIXES = [ "Affiliation:", "Cluster,", "Command & Control", "Development," ].freeze
  # Keep in step with COORDINATION_PREFIXES (checked by a test). Aliased so string-based
  # join detection in legacy query builders is not triggered.
  COORDINATION_IDS_SQL = <<~SQL.squish.freeze
    SELECT coord_items.id FROM items coord_items
    WHERE TRIM(coord_items.name) ILIKE 'Affiliation:%' OR TRIM(coord_items.name) ILIKE 'Cluster,%'
       OR TRIM(coord_items.name) ILIKE 'Command & Control%' OR TRIM(coord_items.name) ILIKE 'Development,%'
  SQL
  scope :coordination, -> { where("items.id IN (#{COORDINATION_IDS_SQL})") }
  scope :without_coordination, -> { where("items.id NOT IN (#{COORDINATION_IDS_SQL})") }

  # "Meals * (ANY/ALL Types)" stands for every "Meals …" item.
  ANY_ALL = %r{\s*\*\s*\(ANY/ALL Types\)\s*\z}i

  def self.coordinator?(user)
    user.present? && (user.priv_admin.present? || user.priv_write.present?)
  end

  def any_all?
    name.to_s.match?(ANY_ALL)
  end

  # Ids of the items a "… * (ANY/ALL Types)" item stands for (its own id included).
  def self.expand_any_all(ids)
    ids = Array(ids).map(&:to_i).uniq
    prefixes = where(id: ids).pluck(:name).filter_map { |name| name.sub(ANY_ALL, "").strip.presence if name.to_s.match?(ANY_ALL) }
    return ids if prefixes.empty?
    patterns = prefixes.flat_map { |prefix| like = sanitize_sql_like(prefix); [ "#{like}, %", "#{like} %" ] }
    children = where(arel_table[:name].matches_any(patterns)).pluck(:id)
    (ids + children).uniq
  end

  def self.visible_to(user)
    Category.show_internal?(user) ? all : public_only
  end

  # Category names this user may see for the item.
  def visible_categories(user)
    Category.show_internal?(user) ? categories.to_a : categories.reject(&:internal?)
  end
  has_many :conditions
  has_many :needs
  has_many :surpluses

  validates_presence_of :name
  validates_uniqueness_of :name

  belongs_to :updated_by_user, class_name: "User", foreign_key: "updated_by_id", optional: true

  def self.find_all_with_uncat(cond = nil)
    cond = "WHERE items.archived_at IS NULL" + (cond ? " AND (#{sanitize_sql(cond)})" : "")
    i = Category.find_by_name("New/Unassigned")&.id
    find_by_sql([ "SELECT items.*,
                  (EXISTS (SELECT * FROM categories_items WHERE item_id = items.id
                                                            AND category_id = ?)
                    AND NOT EXISTS (SELECT * FROM categories_items WHERE item_id = items.id
                                                            AND category_id != ?))
                  AS uncat,
                  (NOT EXISTS (SELECT * FROM categories_items WHERE item_id = items.id))
                  AS nocat FROM items #{cond} ORDER BY upper(items.name);", i, i ])
  end

  def self.items_for_select(category)
    selected = Category.find_by(id: category) unless category.blank? || category.to_s == "All"
    [ [ "All", "All" ] ] + (selected ? selected.items.map { |item| [ item.name, item.id ] } : [])
  end

  private

  # Used by Archivable#purge!.
  def delete_dependents
    Condition.where(item_id: id).delete_all
    categories.clear
  end
end
