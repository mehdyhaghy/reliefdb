require "test_helper"

class CrawlerLimitIntegrationTest < ActionDispatch::IntegrationTest
  BOT = "Mozilla/5.0 (compatible; PerplexityBot/1.0; +https://perplexity.ai/perplexitybot)".freeze
  CHROME = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/153.0.0.0 Safari/537.36".freeze

  setup do
    @original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
  end
  teardown { Rails.cache = @original }

  test "a crawler over its budget is asked to come back; browsers, robots.txt and sitemaps are not counted" do
    Rails.cache.write("crawler-limit/perplexitybot/#{Time.current.to_i / 60}", CrawlerLimit::PER_MINUTE, raw: true)
    get "/about", headers: { "User-Agent" => BOT }
    assert_response :too_many_requests
    assert_equal "60", response.headers["Retry-After"]

    get "/robots.txt", headers: { "User-Agent" => BOT }
    assert_response :success
    get "/sitemap.xml", headers: { "User-Agent" => BOT }
    assert_response :success

    get "/about", headers: { "User-Agent" => "Mozilla/5.0 (compatible; GPTBot/1.4; +https://openai.com/gptbot)" }
    assert_response :success

    get "/about", headers: { "User-Agent" => CHROME }
    assert_response :success
    assert_nil Rails.cache.read("crawler-limit/mozilla/#{Time.current.to_i / 60}", raw: true)
  end
end
