require "net/http"

# Read-only client for the bundled Mailpit test mail server (private network only).
class MailpitClient
  class Unavailable < StandardError; end

  ID = /\A[A-Za-z0-9_-]{1,64}\z/
  Message = Data.define(:id, :from, :to, :subject, :date, :text, :html)

  def initialize(base_url: ENV.fetch("MAILPIT_API_URL", "http://mailpit:8025"), timeout: 2)
    @base = base_url.to_s.delete_suffix("/")
    @timeout = timeout
  end

  def messages(limit: 50)
    Array(get("/api/v1/messages?limit=#{Integer(limit)}")&.dig("messages")).map { |m| build(m) }
  end

  # nil when the id is malformed or the message no longer exists.
  def message(id)
    return unless ID.match?(id.to_s)
    data = get("/api/v1/message/#{id}")
    data && build(data)
  end

  private

  def get(path)
    uri = URI("#{@base}#{path}")
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: @timeout, read_timeout: @timeout) do |http|
      http.request(Net::HTTP::Get.new(uri, "Accept" => "application/json"))
    end
    return if response.is_a?(Net::HTTPNotFound)
    raise Unavailable, "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
    JSON.parse(response.body)
  rescue Unavailable
    raise
  rescue StandardError => e
    raise Unavailable, e.class.name
  end

  def build(m)
    Message.new(id: m["ID"].to_s, from: address(m["From"]), to: Array(m["To"]).map { |a| address(a) }.join(", "),
                subject: m["Subject"].to_s, date: parse_time(m["Date"] || m["Created"]),
                text: m["Text"].to_s, html: m["HTML"].to_s)
  end

  def parse_time(value)
    Time.zone.parse(value.to_s)
  rescue ArgumentError
    nil
  end

  def address(a)
    return "" unless a.is_a?(Hash)
    a["Name"].present? ? "#{a["Name"]} <#{a["Address"]}>" : a["Address"].to_s
  end
end
