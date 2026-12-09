# Admin-chosen row color and icon for a facility type; each overrides its Shelter::FacilityType
# default, and a blank one keeps the default.
class FacilityTypeColor < ApplicationRecord
  HEX_COLOR = /\A#\h{6}\z/

  validates :facility_type, presence: true, uniqueness: true, inclusion: { in: ->(_) { Shelter::FacilityType.levels.keys } }
  validates :color, format: { with: HEX_COLOR }, allow_nil: true
  validates :icon, inclusion: { in: ->(_) { Shelter::FacilityType::ICON_CHOICES } }, allow_nil: true

  before_validation do
    self.color = color.to_s.strip.upcase.presence
    self.icon = icon.to_s.strip.presence
  end

  CACHE_KEY = "facility_type_colors/v2".freeze

  after_commit { ProcessCache.delete(CACHE_KEY); Rails.cache.delete(CACHE_KEY) }

  # Rendered for every facility row; cached until an admin changes a color or icon.
  def self.overrides = all_overrides.transform_values(&:first).compact
  def self.icon_overrides = all_overrides.transform_values(&:last).compact

  def self.all_overrides
    ProcessCache.fetch(CACHE_KEY) { Rails.cache.fetch(CACHE_KEY) { pluck(:facility_type, :color, :icon).to_h { |type, color, icon| [ type, [ color, icon ] ] } } }
  rescue ActiveRecord::StatementInvalid
    {}
  end
end
