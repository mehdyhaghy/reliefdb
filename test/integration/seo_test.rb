require "test_helper"

class SeoTest < ActionDispatch::IntegrationTest
  test "public pages have distinct descriptive metadata" do
    titles = %w[/ /conditions/list /categories/list /items/list /about /about/help /about/contact].map do |path|
      get path
      assert_response :success
      assert_select "title", count: 1
      assert_select "meta[name=description]" do |tags|
        assert tags.first["content"].length.between?(40, 160)
      end
      assert_select "meta[property='og:title']", count: 1
      assert_select "meta[name='twitter:card'][content=summary]", count: 1
      assert_select "meta[name=robots][content='index, follow']"
      assert_select "link[rel=canonical]", count: 1
      css_select("title").first.text
    end
    assert_equal titles.length, titles.uniq.length
  end

  test "facility aliases use the same canonical URL and tracking is excluded" do
    get "/facilities/list?utm_source=test"
    assert_select "link[rel=canonical][href='http://www.example.com/facilities/list']"
    get "/map"
    assert_select "link[rel=canonical][href='http://www.example.com/']"
  end

  test "filtered account and error pages are not indexed" do
    %w[/conditions/list?category=1 /user/login /user/signup /user/forgot_password /does-not-exist].each do |path|
      get path
      follow_redirect! if response.redirect?
      assert_select "meta[name=robots][content='noindex, follow']"
      assert_select "link[rel=canonical]", count: 0
    end
  end

  test "facility details describe the specific facility" do
    get shelter_path(shelters(:first_shelter))
    assert_response :success
    assert_select "title", text: "Test Shelter | Relief Database"
    assert_select "meta[name=description]" do |tags|
      assert_includes tags.first["content"], "Austin, TX"
    end
  end
  test "sitemap and robots point to public canonical pages" do
    get "/sitemap.xml"
    assert_response :success
    assert_includes response.media_type, "xml"
    assert_includes response.body, "<sitemapindex"
    assert_includes response.body, "http://www.example.com/sitemaps/pages.xml"
    get "/sitemaps/pages.xml"
    assert_includes response.body, "http://www.example.com/conditions/list"
    refute_includes response.body, "/user/"
    get "/robots.txt"
    assert_response :success
    assert_includes response.body, "Sitemap: http://www.example.com/sitemap.xml"
  end
end
