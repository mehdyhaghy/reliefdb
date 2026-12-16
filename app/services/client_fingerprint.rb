require "digest"
require "ipaddr"

# What software a visitor's requests come from, from Pingap's access log line, the same way
# whether visitors reach Pingap directly or through Cloudflare (Admin › Visitor stats, Clients).
#
# Direct, Pingap sees the visitor's own TLS handshake and logs its JA4 ("t13d1516h2_..."), which
# names the TLS software whatever the User-Agent claims. Through Cloudflare the handshake Pingap
# sees is Cloudflare's, so the JA4 says nothing about the visitor; Cloudflare passes the browser's
# own request headers, though, and the ones browsers send differently (Accept, the Sec-CH-UA
# client hints, Sec-Fetch-*, Upgrade-Insecure-Requests, Priority) are hashed instead ("h_" and 12
# hex digits). Which one applies is decided per line by the connection's address ("remote"):
# from Cloudflare's addresses (config/cloudflare_ips.txt) or not. Nothing to switch when the site
# moves on or off Cloudflare. Plain Ruby, so the deploy/diagnose_* scripts can load it outside Rails.
module ClientFingerprint
  CLOUDFLARE = File.readlines(File.expand_path("../../config/cloudflare_ips.txt", __dir__), chomp: true)
    .reject { |line| line.empty? || line.start_with?("#") }.map { |range| IPAddr.new(range) }.freeze
  # Access log keys of the request headers hashed through Cloudflare (deploy/pingap/production.toml).
  # Accept-Encoding is left out: Cloudflare sets its own.
  HEADER_KEYS = %w[accept ch_ua ch_mobile ch_platform fetch_site fetch_mode fetch_user upgrade priority].freeze

  module_function

  def for(entry)
    ja4 = direct_ja4(entry)
    return ja4[0, 40] if ja4
    values = HEADER_KEYS.map { |key| entry[key].to_s.strip }
    return if values.all?(&:empty?)
    # The primary language only: the full list is the person's, not the software's.
    values << entry["lang"].to_s[/\A[a-z]{2,3}/i].to_s.downcase
    "h_#{Digest::SHA256.hexdigest(values.join("\n"))[0, 12]}"
  end

  # The visitor's own JA4: logged, and the connection did not come through Cloudflare.
  def direct_ja4(entry)
    ja4 = entry["ja4"].to_s
    ja4 unless ja4.empty? || via_cloudflare?(entry["remote"])
  end

  def via_cloudflare?(address)
    ip = IPAddr.new(address.to_s)
    CLOUDFLARE.any? { |range| range.include?(ip) }
  rescue IPAddr::Error
    false
  end

  # Whether the visitor's TLS handshake can be a browser's. Every browser offers ALPN (h2, or h1
  # for HTTP/1.1; h3 over QUIC), the two characters after the cipher and extension counts in the
  # JA4 ("t13d1517h2_..."). Scripts that claim to be Chrome or Safari often send none ("00"): on
  # 2026-12-10 such clients made 96% of the page loads counted. Through Cloudflare, over plain
  # http, or on a line from before JA4 was logged there is nothing to judge, and the visitor passes.
  def browser_tls?(entry)
    ja4 = direct_ja4(entry)
    ja4.nil? || %w[h2 h1 h3].include?(ja4[8, 2])
  end
end
