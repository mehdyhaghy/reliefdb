# Geocodes one facility after its address changes (runs in-process via Active Job).
class GeocodeFacilityJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound

  def perform(shelter_id)
    FacilityGeocoder.new.run(Shelter.where(id: shelter_id))
  end
end
