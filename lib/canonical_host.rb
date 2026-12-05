# Other names the site answers to (SITE_HOST_ALIASES, such as www.citizencommandcenter.org) send
# visitors to the same path on PUBLIC_SITE_URL with a permanent redirect, so every page has one
# address. Requests for any other host never get here: Rails' host check blocks them first.
class CanonicalHost
  def initialize(app, origin:, aliases:)
    @app = app
    @origin = origin.to_s.delete_suffix("/")
    @aliases = aliases.map(&:downcase)
  end

  def call(env)
    request = Rack::Request.new(env)
    return @app.call(env) unless @aliases.include?(request.host.to_s.downcase)

    # 308 keeps the method and body of a form post or an MCP call.
    [ 308, { "location" => "#{@origin}#{request.fullpath}", "content-type" => "text/plain", "cache-control" => "max-age=3600" }, [] ]
  end

  def self.aliases(value = ENV["SITE_HOST_ALIASES"])
    value.to_s.split(",").map(&:strip).reject(&:empty?)
  end
end
