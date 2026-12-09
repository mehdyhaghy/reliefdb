require "model_extensions"

class Condition < ApplicationRecord
  include Auditable
  # Store real UTF-8 characters: decode HTML character codes and repair legacy encoding damage.
  normalizes(*TextEncodingRepair.columns_for("Condition"), with: ->(value) { TextEncodingRepair.repair(value) })
  belongs_to :shelter
  belongs_to :item
  belongs_to :load, optional: true

  belongs_to :updated_by_user, class_name: "User", foreign_key: "updated_by_id", optional: true

  attr_writer :can_update

  # Delegate facility_type to the shelter
  def facility_type
    shelter&.facility_type
  end

  # Methods expected by the views - delegate shelter attributes
  def shelter_name
    shelter&.name
  end

  def item_name
    item&.name
  end

  # Delegate shelter attributes expected by condition views
  def organization
    shelter&.organization
  end

  def state
    shelter&.state
  end

  def town
    shelter&.town
  end

  def country
    shelter&.country
  end

  def status
    shelter&.status
  end

  def main_phone
    shelter&.main_phone
  end

  def website
    shelter&.website
  end

  def parish
    shelter&.parish
  end
  #-----new code below this line----------------------------------
  GRID_COLS = [ "shelters.name as shelter_name", "shelters.organization", "shelters.state", "shelters.town", "shelters.status", "shelters.main_phone", "shelters.parish", "conditions.updated_at", "categories.name", "items.name as item_name", "conditions.qty_needed", "conditions.surplus_individual", "conditions.urgency", "shelters.country", "shelters.website" ].freeze
  def self.cols = GRID_COLS

  # Grid headers in the visitor's language, by position in `cols` (see Facility.col_names).
  COL_KEYS = %w[name org state city status main_phone county last_update category item needed available urgency country website].freeze
  COL_NAMES = [ "Name", "Org", "State", "City", "Status", "Main Phone", "County", "Last Update", "Category", "Item", "Needed", "Available", "Urgency", "Country", "Website" ].freeze

  COL_SCOPE = "grid_columns.condition"
  include GridColumnNames

  COL_FOR_SORT = [ "upper(shelters.name)", "upper(shelters.organization)", "upper(shelters.state)", "upper(shelters.town)", "shelters.status", "shelters.main_phone", "shelters.parish", "conditions.updated_at", "items.name", "upper(items.name)", "conditions.qty_needed", "conditions.surplus_individual", "conditions.urgency", "shelters.country", "shelters.website" ].freeze
  def self.col_for_sort = COL_FOR_SORT

  SORT_ORDER = [ "ASC", "ASC", "ASC", "ASC", "ASC", "ASC", "ASC", "DESC", "ASC", "ASC", "ASC", "ASC", "ASC", "ASC", "ASC" ].freeze
  def self.sort_order = SORT_ORDER

  def can_update(user)
    if user.nil?
      false
    else
      self.shelter.users.collect { |u|u.id }.include?(user.id)
    end
  end

  def is_this_user
    # This method is used in views to check if current user can edit
    # For now, return 't' to allow editing (can be enhanced with session user check)
    "t"
  end

  def need_qty
    if self[:type].to_s != "Need"
      return nil
    end
    if qty_needed.nil?
      I18n.t("levels.quantity.needed", default: "Needed")
    else
      qty_needed.to_s + " " + (packaged_as.blank? ? "" : "(" + packaged_as + ")")
    end
  end
  def avail_qty
    if self[:type].to_s != "Surplus"
      return nil
    end
    if surplus_individual.nil?
      I18n.t("levels.quantity.available", default: "Available")
    else
      surplus_individual.to_s + " " + (packaged_as.blank? ? "" : "(" + packaged_as + ")")
    end
  end
  #-----new code above this line----------------------------------


  def name
    item.name + " at " + shelter.name
  end

  COLS = [ "Map", "State", "Region", "County", "Town", "Org", "Facility", "Status", "Hours", "Avail", "Item", "Urgency", "Qty", "Update" ]

  @@SORTS = {
             "Avail" => "conditions.type DESC",
             "Item" => blank_last_sort("items.name"),
             "Facility" => blank_last_sort("shelters.name"),
             "Update" => "conditions.updated_at DESC",
             "Urgency" => "conditions.urgency",
             "Distance" => "distance",
             "Qty" => "conditions.surplus_individual DESC, conditions.qty_needed DESC"
            }

  def self.sorts
    Shelter.sorts.reject { |k, v| not COLS.include?(k) }.merge(@@SORTS)
  end

  def self.default_sort_name
    "Avail/State/City"
  end

  def self.last_sort
    "Item"
  end

  def self.show_conds
    "1=1"  # Always show conditions now that loads are removed
  end

  def self.condition_conditions(conditions = nil, category = nil, catomit = nil)
    if conditions
      conditions = "WHERE " + sanitize_sql(conditions)
      conditions += " AND conditions.shelter_id = shelters.id AND conditions.item_id = items.id"
    else
      conditions = "WHERE conditions.shelter_id = shelters.id AND conditions.item_id = items.id"
    end
    conditions += " AND #{show_conds}"
    if category
      conditions += " AND items.id = categories_items.item_id AND categories_items.category_id = #{category.id}"
      conditions = ",categories,categories_items " + conditions
    end
    if catomit
      conditions += " AND items.id = categories_items.item_id AND categories_items.category_id NOT IN('15','47')"
      conditions = ",categories_items " + conditions
    end
    conditions
  end

  def self.count_ids_for(conditions = nil, category = nil, catomit = nil)
    query = build_secure_condition_query(conditions, category, catomit)
    query.distinct.count(:id)
  end

  def self.condition_ids_for(conditions = nil, order = nil, limit = nil, offset = nil, category = nil, catomit = nil)
    query = build_secure_condition_query(conditions, category, catomit)

    if order.present?
      query = query.order(sanitize_sql_for_order(order))
    end

    query = query.limit(limit.to_i) if limit
    query = query.offset(offset.to_i) if offset

    query.distinct.pluck(:id)
  end

  private

  def self.build_secure_condition_query(conditions = nil, category = nil, catomit = nil)
    query = joins(:shelter, :item)

    # Apply show_conds filter
    query = query.where(show_conds)

    # Apply custom conditions if provided
    if conditions.present?
      query = query.where(conditions)
    end

    # Apply category filter
    if category
      query = query.joins(:categories_items).where("categories_items.category_id = ?", category.id)
    end

    # Apply category omit filter
    if catomit
      query = query.joins(:categories_items).where.not("categories_items.category_id" => [ "15", "47" ])
    end

    query
  end
end
