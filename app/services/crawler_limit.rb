# A budget per crawler, for crawlers that name themselves (PerplexityBot, GPTBot, Googlebot and the
# like). The proxy limits each address, but a crawler spreads its requests over many addresses:
# on 2026-12-10 PerplexityBot made 105,000 requests from 9 of them. Counting by name keeps every
# crawler welcome at a pace that is plenty to read the whole site each day, while people and
# their browsers are never counted here.
module CrawlerLimit
  # Two requests a second, about 170,000 a day, per crawler.
  PER_MINUTE = 120
  RETRY_AFTER = 60
  # The crawler's own name in its User-Agent ("PerplexityBot/1.0" -> "perplexitybot").
  NAME = /([a-z][\w.-]*?(?:bot|crawler|spider|scraper|slurp|fetcher))\b/i

  # The crawler's name, or nil for a browser. It must be one the browser gem calls a bot, and also
  # look like a crawler: a tool that does not claim to be Mozilla, or an agent that gives a
  # versioned crawler name ("PerplexityBot/1.0") or a contact address ("+https://...", "@").
  # The browser gem also calls some phones bots ("CUBOT X30"); their owners are left alone.
  # An agent without a recognizable name is counted by its first word ("python-requests/2.32").
  def self.name_for(agent)
    agent = agent.to_s
    return nil unless Browser.new(agent).bot?
    named = agent[%r{#{NAME.source}/}i, 1]
    return nil if agent.start_with?("Mozilla/") && !named && !agent.match?(%r{\+?https?://|@})
    (named || agent[NAME, 1] || agent[/\A[\w.-]+/] || "unnamed").downcase.first(40)
  end

  # Counts one request for the crawler in this minute; true when it is over the budget.
  def self.over?(name, now: Time.current)
    minute = now.to_i / 60
    count = Rails.cache.increment("crawler-limit/#{name}/#{minute}", 1, expires_in: 2.minutes)
    count.to_i > PER_MINUTE
  end
end
