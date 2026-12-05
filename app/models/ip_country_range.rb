require "csv"
require "net/http"

# IP address ranges mapped to countries, from the sapics/ip-location-db "user-country"
# database (PDDL 1.0, public domain; no attribution required). Lookups stay on this server.
class IpCountryRange < ApplicationRecord
  SOURCE = "https://github.com/sapics/ip-location-db/releases/download/latest/user-country-%s.csv".freeze
  STALE_AFTER = 30.days

  # ISO country code for an IP address, or nil when unknown or private.
  def self.country_for(ip)
    address = IPAddr.new(ip.to_s)
    return if address.private? || address.loopback? || address.link_local?
    row = where("start_ip <= ?::inet", address.to_s).order(start_ip: :desc).pick(:end_ip, :country)
    row[1] if row && IPAddr.new(row[0].to_s).to_range.last >= address
  rescue IPAddr::Error, ArgumentError
    nil
  end

  # The load time is kept as the table comment, so it survives container rebuilds.
  def self.loaded_at
    comment = connection.select_value("SELECT obj_description('ip_country_ranges'::regclass, 'pg_class')")
    Time.zone.parse(comment.to_s) if comment.present?
  rescue ArgumentError
    nil
  end

  def self.stale?
    !exists? || loaded_at.nil? || loaded_at < STALE_AFTER.ago
  end

  # Downloads the IPv4 and IPv6 ranges and replaces the table in one transaction.
  def self.update!(logger: Rails.logger)
    rows = %w[ipv4 ipv6].flat_map { |family| download(format(SOURCE, family)) }
    raise "No IP ranges downloaded" if rows.size < 1000
    transaction do
      delete_all
      rows.each_slice(5_000) { |slice| insert_all(slice.map { |start_ip, end_ip, country| { start_ip:, end_ip:, country: } }) }
      connection.execute("COMMENT ON TABLE ip_country_ranges IS #{connection.quote(Time.current.iso8601)}")
    end
    logger.info("Loaded #{rows.size} IP country ranges")
    rows.size
  end

  def self.download(url, redirects = 5)
    uri = URI(url)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 10, read_timeout: 120) do |http|
      http.request(Net::HTTP::Get.new(uri))
    end
    return download(response["location"], redirects - 1) if response.is_a?(Net::HTTPRedirection) && redirects.positive?
    raise "Download failed (#{response.code}) for #{url}" unless response.is_a?(Net::HTTPSuccess)
    CSV.parse(response.body).filter_map do |start_ip, end_ip, country|
      [ start_ip, end_ip, country.upcase ] if country.to_s.match?(/\A[A-Za-z]{2}\z/)
    end
  end
end
