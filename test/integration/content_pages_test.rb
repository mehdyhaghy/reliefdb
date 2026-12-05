require "test_helper"

class ContentPagesTest < ActionDispatch::IntegrationTest
  test "content pages render with a single h1 and the content layout" do
    [ "/about", "/about/help", "/about/faq", "/about/donate", "/quick/start",
      "/about/help?id=facility", "/about/help?id=conditions", "/about/help?id=search" ].each do |path|
      get path
      assert_response :success, path
      assert_select "main .content-page", 1, path
      assert_select "main h1", 1, path
    end
  end

  test "help uses accessible disclosures for FAQ entries and no legacy screenshots" do
    entry = FaqEntry.first
    get "/about/help"
    assert_select "details##{entry.id} > summary", text: entry.title if entry
    assert_select "nav.content-toc a[href='#entering-facilities']"
    get "/about/help", params: { id: "facility" }
    assert_select "img[src*='fachelp']", 0
  end

  test "donate page keeps the payment details" do
    get "/about/donate"
    assert_match(/PO Box 2525/, response.body)
    assert_select "a[href='mailto:donations@citizenactionteam.org']"
  end

  test "quick start content is sanitized and keeps one page heading" do
    get "/quick/start"
    assert_select ".quick-start-content h1", 0
    assert_select ".quick-start-content script", 0
    assert_select ".quick-start-content a[href]", minimum: 1
  end
end
