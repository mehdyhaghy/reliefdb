require "test_helper"

class BrowserSupportTest < ActionDispatch::IntegrationTest
  OLD_IOS_SAFARI = "Mozilla/5.0 (iPhone; CPU iPhone OS 15_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.6 Mobile/15E148 Safari/604.1"
  OLD_OPERA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/104.0.0.0 Safari/537.36 OPR/90.0.4480.84"
  ANCIENT_CHROME = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/90.0.4430.212 Safari/537.36"
  WINDOWS7_FIREFOX = "Mozilla/5.0 (Windows NT 6.1; Win64; x64; rv:72.0) Gecko/20100101 Firefox/72.0"
  OLD_IPHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 12_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/12.1.2 Mobile/15E148 Safari/604.1"
  WINDOWS_XP_FIREFOX = "Mozilla/5.0 (Windows NT 5.1; rv:52.0) Gecko/20100101 Firefox/52.0"

  test "older but capable browsers are allowed" do
    [ OLD_IOS_SAFARI, OLD_OPERA ].each do |agent|
      get root_path, headers: { "User-Agent" => agent }
      assert_not_equal 406, response.status, agent
    end
  end

  test "very old browsers are blocked and their user agent is logged" do
    log = StringIO.new
    original = Rails.logger
    Rails.logger = ActiveSupport::Logger.new(log)
    get root_path, headers: { "User-Agent" => ANCIENT_CHROME }
    assert_response :not_acceptable
    assert_includes log.string, "Unsupported browser blocked"
    assert_includes log.string, "Chrome/90"
  ensure
    Rails.logger = original
  end

  # Bug bash 261016-032: the page says which browser and system it found and where to get a new browser.
  test "the blocked page links to the browsers' own download pages" do
    get root_path, headers: { "User-Agent" => ANCIENT_CHROME }
    assert_select "h1", "Please update your browser"
    assert_select "p.yours", "You're using Chrome 90 on Windows."
    assert_select "ul.downloads a[href='https://www.mozilla.org/firefox/new/']", "Download Firefox"
    assert_select "ul.downloads a[href='https://www.google.com/chrome/']", "Download Chrome"
    assert_select "ul.downloads a[href='https://brave.com/download/']", "Download Brave"
    assert_select "script", count: 0
  end

  test "Windows 7 and 8 are sent to Firefox only, since Chrome and Brave no longer install there" do
    get root_path, headers: { "User-Agent" => WINDOWS7_FIREFOX }
    assert_response :not_acceptable
    assert_select "p.yours", "You're using Firefox 72 on Windows 7."
    assert_select "p.note", "Chrome and Brave no longer install on Windows 7; Firefox still does."
    assert_select "ul.downloads a", count: 1
    assert_select "ul.downloads a[href='https://www.mozilla.org/firefox/new/']"
  end

  test "old iPhones are told to update the device, and old Windows to use another device" do
    get root_path, headers: { "User-Agent" => OLD_IPHONE }
    assert_select "p.note", /Software Update/
    assert_select "ul.downloads", count: 0
    get root_path, headers: { "User-Agent" => WINDOWS_XP_FIREFOX }
    assert_select "p.note", /Windows XP is too old/
    assert_select "ul.downloads", count: 0
  end

  test "the blocked page follows the interface language" do
    get root_path(locale: "es"), headers: { "User-Agent" => WINDOWS7_FIREFOX }
    assert_select "h1", "Actualice su navegador"
    assert_select "ul.downloads a", "Descargar Firefox"
  end
end
