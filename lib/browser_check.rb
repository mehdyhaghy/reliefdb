require "openssl"
require "securerandom"

# Crawlers walk every link with a query string (map and list filters, contact links, exports)
# from over a hundred thousand home addresses, one request each, with a real browser's headers,
# so per-address limits never trip and Cloudflare's free bot protection lets them through.
#
# A page load with a query string must carry a cookie that only a browser running JavaScript
# sets: without it the visitor gets a tiny page (no session, no database)
# that sets the cookie and reloads. The cookie is bound to the visitor's address and the day,
# so a crawler that changes address on every request never gets through. People see one
# reload a day; requests a page makes (fetch, Sec-Fetch-Dest other than document) pass.
class BrowserCheck
  COOKIE = "rdb_ok".freeze
  # Called by tools and health checks, not browsers.
  EXEMPT = %r{\A/(?:api|mcp|up|assets|rails)(?:[/.]|\z)}
  NAVIGATION = %w[document iframe].freeze

  def initialize(app, enabled: Rails.env.production?, secret: nil)
    @app = app
    @enabled = enabled
    @secret = secret
  end

  def call(env)
    return @app.call(env) unless @enabled && guarded?(env)

    ip = (env["action_dispatch.remote_ip"] || env["REMOTE_ADDR"]).to_s
    return @app.call(env) if passed?(env, ip)

    challenge(token(ip, Date.current))
  end

  def token(ip, date) = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{ip}|#{date.iso8601}")[0, 32]

  private

  def guarded?(env)
    %w[GET HEAD].include?(env["REQUEST_METHOD"]) && !env["QUERY_STRING"].to_s.empty? &&
      !EXEMPT.match?(env["PATH_INFO"].to_s) && navigation?(env["HTTP_SEC_FETCH_DEST"])
  end

  # Browsers name what they fetch; tools that send no Sec-Fetch-Dest are treated as page loads.
  def navigation?(dest) = dest.nil? || dest.empty? || NAVIGATION.include?(dest)

  def passed?(env, ip)
    value = Rack::Utils.parse_cookies(env)[COOKIE].to_s
    return false unless value.length == 32

    today = Date.current
    [ today, today - 1 ].any? { |date| Rack::Utils.secure_compare(value, token(ip, date)) }
  end

  def challenge(value)
    nonce = SecureRandom.base64(16)
    body = <<~HTML
      <!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="robots" content="noindex">
      <meta name="viewport" content="width=device-width, initial-scale=1"><title>The Relief Database</title></head>
      <body><p>Loading…</p><noscript><p>Please turn on JavaScript to view this page.</p></noscript>
      <script nonce="#{nonce}">document.cookie="#{COOKIE}=#{value}; path=/; max-age=172800; SameSite=Lax"+(location.protocol==="https:"?"; Secure":"");location.reload();</script>
      </body></html>
    HTML
    headers = {
      "content-type" => "text/html; charset=utf-8",
      "cache-control" => "no-store",
      "x-robots-tag" => "noindex",
      "content-security-policy" => "default-src 'none'; script-src 'nonce-#{nonce}'"
    }
    [ 200, headers, [ body ] ]
  end

  def secret = @secret ||= Rails.application.key_generator.generate_key("browser check")
end
