require "test_helper"

class AnalyticsTest < ActionDispatch::IntegrationTest
  test "no analytics script without a measurement ID" do
    get "/about"
    assert_no_match(/googletagmanager|google-analytics/, response.body)
  end

  test "GA4 tag uses the configured measurement ID and the CSP nonce, only after optional cookies are accepted" do
    ENV["GA_MEASUREMENT_ID"] = "G-TEST123"
    get "/about"
    assert_no_match(/googletagmanager/, response.body)
    cookies[:cookie_consent] = "accepted"
    get "/about"
    assert_select "script[src='https://www.googletagmanager.com/gtag/js?id=G-TEST123'][nonce]"
    assert_includes response.body, %(gtag('config', "G-TEST123"))
  ensure
    ENV.delete("GA_MEASUREMENT_ID")
  end

  test "Tag Manager container loads with the CSP nonce, only after optional cookies are accepted" do
    ENV["GTM_CONTAINER_ID"] = "GTM-TEST123"
    get "/about"
    assert_no_match(/googletagmanager/, response.body)
    cookies[:cookie_consent] = "accepted"
    get "/about"
    assert_select "script[nonce]", text: /gtm\.js\?id=.*"GTM-TEST123"/m
    assert_includes response.body, "'gtm.start'"
    get "/about/cookies"
    assert_includes response.body, "<code>_ga</code>"
  ensure
    ENV.delete("GTM_CONTAINER_ID")
  end
end
