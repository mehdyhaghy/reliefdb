namespace :geocode do
  desc "Geocode facilities without coordinates (Census batch, then Nominatim at 1 request/second)"
  task missing: :environment do
    puts "Facilities without coordinates: #{FacilityGeocoder.missing.count}"
    stats = FacilityGeocoder.new(logger: Logger.new($stdout)).run
    puts stats.to_h.inspect
    puts "Still without coordinates: #{FacilityGeocoder.missing.count}"
  end

  desc "Export geocoded coordinates to CSV (FILE=path), with an address fingerprint"
  task export: :environment do
    file = ENV.fetch("FILE")
    CSV.open(file, "w") do |csv|
      csv << %w[id latitude longitude geocoded_at geocode_source geocode_precision fingerprint]
      Shelter.where.not(geocoded_at: nil).where.not(latitude: nil).find_each do |s|
        csv << [ s.id, s.latitude, s.longitude, s.geocoded_at.iso8601, s.geocode_source, s.geocode_precision, GeocodeFingerprint.for(s) ]
      end
    end
    puts "Exported to #{file}"
  end

  desc "Apply exported coordinates (FILE=path) to facilities that still lack them and whose address is unchanged"
  task import: :environment do
    applied = skipped = 0
    CSV.foreach(ENV.fetch("FILE"), headers: true) do |row|
      shelter = FacilityGeocoder.missing.find_by(id: row["id"])
      if shelter && GeocodeFingerprint.for(shelter) == row["fingerprint"]
        shelter.update_columns(latitude: row["latitude"].to_f, longitude: row["longitude"].to_f, geocoded_at: Time.zone.parse(row["geocoded_at"]),
                               geocode_source: row["geocode_source"], geocode_precision: row["geocode_precision"], geocode_status: nil)
        applied += 1
      else
        skipped += 1
      end
    end
    puts "Applied: #{applied}, skipped: #{skipped}, still without coordinates: #{FacilityGeocoder.missing.count}"
  end
end

module GeocodeFingerprint
  def self.for(shelter)
    Digest::SHA256.hexdigest([ shelter.address, shelter.town, shelter.parish, shelter.state, shelter.zip ].map(&:to_s).join("\u0000"))[0, 16]
  end
end
