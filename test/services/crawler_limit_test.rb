require "test_helper"

class CrawlerLimitTest < ActiveSupport::TestCase
  test "crawlers are named by the name in their user agent; browsers and phones are not crawlers" do
    {
      "Mozilla/5.0 (compatible; PerplexityBot/1.0; +https://perplexity.ai/perplexitybot)" => "perplexitybot",
      "Mozilla/5.0 AppleWebKit/537.36 (KHTML, like Gecko; compatible; GPTBot/1.4; +https://openai.com/gptbot)" => "gptbot",
      "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)" => "googlebot",
      "Mozilla/5.0 (compatible; AhrefsBot/7.0; +http://ahrefs.com/robot/)" => "ahrefsbot",
      "curl/8.5.0" => "curl"
    }.each { |agent, name| assert_equal name, CrawlerLimit.name_for(agent), agent }

    [ "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/153.0.0.0 Safari/537.36",
      "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Version/18.0 Mobile/15E148 Safari/604.1",
      "Mozilla/5.0 (Linux; Android 10; CUBOT X30) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36" ].each do |agent|
      assert_nil CrawlerLimit.name_for(agent), agent
    end
  end

  test "each crawler has its own budget a minute" do
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    now = Time.utc(2026, 12, 11, 3, 0, 5)
    CrawlerLimit::PER_MINUTE.times { assert_not CrawlerLimit.over?("perplexitybot", now: now) }
    assert CrawlerLimit.over?("perplexitybot", now: now)
    assert_not CrawlerLimit.over?("gptbot", now: now), "another crawler is counted on its own"
    assert_not CrawlerLimit.over?("perplexitybot", now: now + 1.minute), "a new minute starts a new budget"
  ensure
    Rails.cache = original
  end
end
