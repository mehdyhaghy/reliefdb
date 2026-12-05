class Facility < ApplicationRecord
  self.table_name = "shelters"
  has_many :users
  default_scope { where(archived_at: nil) }

  def self.cols
    [ "shelters.name", "shelters.organization", "shelters.main_phone", "shelters.state", "shelters.country", "shelters.region",
       "shelters.parish", "shelters.town", "shelters.status", "shelters.updated_at", "shelters.cond_updated_at", "shelters.facility_type", "shelters.address", "shelters.website" ]
  end

  # Columns available in the grid but hidden unless asked for (e.g. by data-quality links).
  DEFAULT_HIDDEN = [ "shelters.address" ].freeze

  # Grid headers in the visitor's language, by position in `cols` (callers look headers up
  # with cols.index, so the column keys themselves never change).
  COL_KEYS = %w[name org main_phone state country region county city status last_update last_item_update type address website].freeze
  COL_NAMES = [ "Name", "Org", "Main Phone", "State", "Country", "Region",
       "County", "City", "Status", "Last Update", "Last Item Update", "Type", "Address", "Website" ].freeze

  def self.col_names
    COL_KEYS.zip(COL_NAMES).map { |key, english| I18n.t(key, scope: "grid_columns.facility", default: english) }
  end

  def self.col_for_sort
    [ "upper(shelters.name)", "upper(shelters.organization)", "shelters.main_phone", "upper(shelters.state)", "shelters.country", "upper(shelters.region)",
       "upper(shelters.parish)", "upper(shelters.town)", "shelters.status", "shelters.updated_at", "shelters.cond_updated_at", "shelters.facility_type", "upper(shelters.address)", "shelters.website" ]
  end

  def self.sort_order
    [ "ASC", "ASC", "ASC", "ASC", "ASC", "ASC", "ASC", "ASC", "ASC", "DESC", "DESC", "ASC", "ASC", "ASC" ]
  end
end
