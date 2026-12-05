namespace :mailjet do
  desc "Point Mailjet's unsubscribe, spam and bounce reports at this site (needs MAILJET_EVENTS_SECRET and PUBLIC_SITE_URL)"
  task register_events: :environment do
    require "net/http"
    secret = ENV.fetch("MAILJET_EVENTS_SECRET")
    abort "MAILJET_EVENTS_SECRET must be at least 32 characters" if secret.length < 32
    url = "#{ENV.fetch("PUBLIC_SITE_URL").chomp("/")}/mailjet/events/#{secret}"
    api = URI("https://api.mailjet.com/v3/REST/eventcallbackurl")
    Net::HTTP.start(api.host, api.port, use_ssl: true) do |http|
      %w[unsub spam bounce].each do |type|
        request = Net::HTTP::Post.new(api, "Content-Type" => "application/json")
        request.basic_auth(ENV.fetch("SMTP_USERNAME"), ENV.fetch("SMTP_PASSWORD"))
        request.body = { EventType: type, Url: url, Status: "alive", Version: 2, IsBackup: false }.to_json
        response = http.request(request)
        puts "#{type}: #{response.code} #{response.code.start_with?("2") ? "registered" : response.body.to_s.first(200)}"
      end
    end
  end
end
