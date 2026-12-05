# Rough bounding boxes of US states and of the countries with facilities, to catch map positions
# that are plainly in the wrong place (swapped latitude/longitude, a same-name town in another state).
# Boxes are [min_lat, max_lat, min_lng, max_lng]; checks allow TOLERANCE degrees around them.
module MapRegions
  TOLERANCE = 0.15

  STATE_BOXES = {
    "AL" => [ 30.1, 35.1, -88.5, -84.9 ], "AK" => [ 51.2, 71.5, -180, -129.9 ], "AZ" => [ 31.3, 37.0, -114.9, -109.0 ],
    "AR" => [ 33.0, 36.5, -94.7, -89.6 ], "CA" => [ 32.5, 42.0, -124.5, -114.1 ], "CO" => [ 36.99, 41.0, -109.1, -102.0 ],
    "CT" => [ 40.95, 42.05, -73.75, -71.78 ], "DE" => [ 38.45, 39.84, -75.8, -75.04 ], "DC" => [ 38.79, 39.0, -77.12, -76.9 ],
    "FL" => [ 24.4, 31.0, -87.7, -80.0 ], "GA" => [ 30.35, 35.0, -85.6, -80.8 ], "HI" => [ 18.9, 22.25, -160.3, -154.8 ],
    "ID" => [ 42.0, 49.0, -117.25, -111.0 ], "IL" => [ 36.97, 42.51, -91.52, -87.0 ], "IN" => [ 37.77, 41.77, -88.1, -84.78 ],
    "IA" => [ 40.37, 43.5, -96.64, -90.14 ], "KS" => [ 36.99, 40.0, -102.05, -94.59 ], "KY" => [ 36.5, 39.15, -89.57, -81.96 ],
    "LA" => [ 28.9, 33.02, -94.05, -88.8 ], "ME" => [ 43.06, 47.46, -71.08, -66.95 ], "MD" => [ 37.9, 39.72, -79.49, -75.05 ],
    "MA" => [ 41.24, 42.89, -73.51, -69.93 ], "MI" => [ 41.7, 48.3, -90.42, -82.41 ], "MN" => [ 43.5, 49.38, -97.24, -89.49 ],
    "MS" => [ 30.17, 35.0, -91.66, -88.1 ], "MO" => [ 35.99, 40.61, -95.77, -89.1 ], "MT" => [ 44.36, 49.0, -116.05, -104.04 ],
    "NE" => [ 40.0, 43.0, -104.05, -95.31 ], "NV" => [ 35.0, 42.0, -120.0, -114.04 ], "NH" => [ 42.7, 45.31, -72.56, -70.6 ],
    "NJ" => [ 38.93, 41.36, -75.56, -73.89 ], "NM" => [ 31.33, 37.0, -109.05, -103.0 ], "NY" => [ 40.5, 45.02, -79.76, -71.85 ],
    "NC" => [ 33.84, 36.59, -84.32, -75.46 ], "ND" => [ 45.94, 49.0, -104.05, -96.55 ], "OH" => [ 38.4, 42.3, -84.82, -80.52 ],
    "OK" => [ 33.62, 37.0, -103.0, -94.43 ], "OR" => [ 41.99, 46.29, -124.57, -116.46 ], "PA" => [ 39.72, 42.27, -80.52, -74.69 ],
    "RI" => [ 41.15, 42.02, -71.86, -71.12 ], "SC" => [ 32.03, 35.22, -83.35, -78.54 ], "SD" => [ 42.48, 45.95, -104.06, -96.44 ],
    "TN" => [ 34.98, 36.68, -90.31, -81.65 ], "TX" => [ 25.84, 36.5, -106.65, -93.51 ], "UT" => [ 37.0, 42.0, -114.05, -109.04 ],
    "VT" => [ 42.73, 45.02, -73.44, -71.46 ], "VA" => [ 36.54, 39.47, -83.68, -75.24 ], "WA" => [ 45.54, 49.0, -124.85, -116.92 ],
    "WV" => [ 37.2, 40.64, -82.64, -77.72 ], "WI" => [ 42.49, 47.08, -92.89, -86.25 ], "WY" => [ 40.99, 45.01, -111.06, -104.05 ],
    "PR" => [ 17.88, 18.52, -67.95, -65.22 ], "VI" => [ 17.67, 18.42, -65.09, -64.56 ], "GU" => [ 13.23, 13.66, 144.6, 144.96 ],
    "AS" => [ -14.6, -11.0, -171.1, -168.1 ], "MP" => [ 14.1, 20.6, 144.8, 146.1 ]
  }.freeze

  COUNTRY_BOXES = {
    "HT" => [ 18.0, 20.1, -74.5, -71.6 ], "PK" => [ 23.6, 37.1, 60.8, 77.9 ], "JP" => [ 24.0, 45.6, 122.9, 146.0 ],
    "NZ" => [ -47.4, -34.3, 166.3, 178.6 ], "IN" => [ 6.7, 35.7, 68.1, 97.4 ], "CL" => [ -56, -17.5, -75.7, -66.4 ],
    "PH" => [ 4.5, 21.2, 116.9, 126.7 ], "AU" => [ -43.7, -10.6, 113.1, 153.7 ], "CA" => [ 41.6, 83.2, -141, -52.6 ],
    "ID" => [ -11.0, 6.1, 95.0, 141.1 ], "GB" => [ 49.8, 60.9, -8.7, 1.8 ], "DO" => [ 17.5, 20.0, -72.1, -68.3 ],
    "BR" => [ -33.8, 5.3, -74.0, -34.7 ], "MX" => [ 14.5, 32.8, -118.4, -86.7 ], "BD" => [ 20.6, 26.7, 88.0, 92.7 ],
    "SG" => [ 1.15, 1.48, 103.6, 104.1 ], "ES" => [ 27.6, 43.8, -18.2, 4.4 ], "CN" => [ 18, 53.6, 73.5, 134.8 ],
    "BZ" => [ 15.9, 18.5, -89.25, -87.5 ], "MM" => [ 9.6, 28.6, 92.2, 101.2 ], "NL" => [ 50.75, 53.6, 3.3, 7.25 ],
    "PS" => [ 31.2, 32.6, 34.2, 35.6 ], "TR" => [ 35.8, 42.1, 26, 44.8 ], "AF" => [ 29.4, 38.5, 60.5, 74.9 ],
    "NP" => [ 26.3, 30.5, 80.0, 88.3 ], "US" => [ 18.9, 71.5, -180, -66.9 ]
  }.freeze

  module_function

  def valid?(lat, lng)
    lat.present? && lng.present? && lat.to_f.between?(-90, 90) && lng.to_f.between?(-180, 180) && !(lat.to_f.zero? && lng.to_f.zero?)
  end

  def inside?(box, lat, lng)
    box.present? && lat.to_f.between?(box[0] - TOLERANCE, box[1] + TOLERANCE) && lng.to_f.between?(box[2] - TOLERANCE, box[3] + TOLERANCE)
  end

  def state_code(shelter) = shelter.state.to_s.strip.upcase

  # Country code, US for a blank country with a US state.
  def country_code(shelter)
    code = shelter.country.to_s.strip.upcase
    code.blank? && STATE_BOXES.key?(state_code(shelter)) ? "US" : code
  end

  # The box the facility must be in: its state for US facilities, else its country; nil when unknown.
  def box_for(shelter)
    country_code(shelter) == "US" ? STATE_BOXES[state_code(shelter)] : COUNTRY_BOXES[country_code(shelter)]
  end

  # False only when a box is known and the point is outside it (or the point is not a position at all).
  def plausible?(shelter, lat, lng)
    return false unless valid?(lat, lng)
    box = box_for(shelter)
    box.nil? || inside?(box, lat, lng)
  end

  def states_at(lat, lng) = STATE_BOXES.select { |_, box| inside?(box, lat, lng) }.keys
end
