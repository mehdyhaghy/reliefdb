# Distances in the page's units: miles on English pages, kilometres in the other languages.
module DistanceHelper
  METERS_PER_MILE = 1609.344

  def metric_distances? = I18n.locale != :en

  # "50 mi" or "80 km" for a match radius, which is kept in miles.
  def radius_label(miles)
    metric_distances? ? t("conditions.matches.km", count: (miles * METERS_PER_MILE / 1000).round) : t("conditions.matches.miles", count: miles)
  end

  def distance_label(meters)
    metric_distances? ? t("conditions.matches.km", count: (meters / 1000.0).round) : t("conditions.matches.miles", count: (meters / METERS_PER_MILE).round)
  end
end
