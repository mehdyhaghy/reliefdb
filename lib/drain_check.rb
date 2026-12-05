# During a zero-downtime deploy (deploy/roll_web.sh) the container being replaced reports
# itself unhealthy on /up, so the proxy stops sending it visitors before it is stopped.
class DrainCheck
  FLAG = "/tmp/draining".freeze

  def initialize(app, flag: FLAG)
    @app = app
    @flag = flag
  end

  def call(env)
    if env["PATH_INFO"] == "/up" && File.exist?(@flag)
      [ 503, { "content-type" => "text/plain", "cache-control" => "no-store" }, [ "draining" ] ]
    else
      @app.call(env)
    end
  end
end
