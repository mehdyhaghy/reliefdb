# Log lines start with a UTC timestamp and the level, like the proxy's access log:
# "2026-10-14T05:53:33.967Z INFO [request-id] Completed 200 OK in 18ms".
class TimestampedLogFormatter < ActiveSupport::Logger::SimpleFormatter
  def call(severity, time, _progname, msg)
    "#{time.utc.iso8601(3)} #{severity} #{msg2str(msg)}\n"
  end

  private

  def msg2str(msg)
    case msg
    when String then msg
    when Exception then "#{msg.message} (#{msg.class})"
    else msg.inspect
    end
  end
end
