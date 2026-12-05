# The header "Medical" link lists Medical Facilities (the gold map type) instead of medical items
# (bug bash 261016-029). Only the unchanged default line is rewritten.
class MedicalQuickLinkToFacilityType < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      UPDATE site_settings
      SET quick_links = regexp_replace(quick_links, '^[ \\t\\r]*Medical[ \\t\\r]*\\|[ \\t\\r]*Medical[ \\t\\r]*$', 'Medical | type:Medical Facility', 'n')
    SQL
    Rails.cache.delete("site_settings/v2")
  end

  def down
    execute <<~SQL
      UPDATE site_settings
      SET quick_links = regexp_replace(quick_links, '^[ \\t\\r]*Medical[ \\t\\r]*\\|[ \\t\\r]*type:Medical Facility[ \\t\\r]*$', 'Medical | Medical', 'n')
    SQL
    Rails.cache.delete("site_settings/v2")
  end
end
