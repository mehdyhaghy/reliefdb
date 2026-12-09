class Facility < ApplicationRecord
  self.table_name = "shelters"
  has_many :users
  default_scope { where(archived_at: nil) }

  GRID_COLS = [ "shelters.name", "shelters.organization", "shelters.main_phone", "shelters.state", "shelters.country", "shelters.region",
       "shelters.parish", "shelters.town", "shelters.status", "shelters.updated_at", "shelters.cond_updated_at", "shelters.facility_type", "shelters.address", "shelters.website" ].freeze
  def self.cols = GRID_COLS

  # Columns available in the grid but hidden unless asked for (e.g. by data-quality links).
  DEFAULT_HIDDEN = [ "shelters.address" ].freeze

  # Grid headers in the visitor's language, by position in `cols` (callers look headers up
  # with cols.index, so the column keys themselves never change).
  COL_KEYS = %w[name org main_phone state country region county city status last_update last_item_update type address website].freeze
  COL_NAMES = [ "Name", "Org", "Main Phone", "State", "Country", "Region",
       "County", "City", "Status", "Last Update", "Last Item Update", "Type", "Address", "Website" ].freeze

  COL_SCOPE = "grid_columns.facility"
  include GridColumnNames

  COL_FOR_SORT = [ "upper(shelters.name)", "upper(shelters.organization)", "shelters.main_phone", "upper(shelters.state)", "shelters.country", "upper(shelters.region)",
       "upper(shelters.parish)", "upper(shelters.town)", "shelters.status", "shelters.updated_at", "shelters.cond_updated_at", "shelters.facility_type", "upper(shelters.address)", "shelters.website" ].freeze
  def self.col_for_sort = COL_FOR_SORT

  SORT_ORDER = [ "ASC", "ASC", "ASC", "ASC", "ASC", "ASC", "ASC", "ASC", "ASC", "DESC", "DESC", "ASC", "ASC", "ASC" ].freeze
  def self.sort_order = SORT_ORDER
end
