require "test_helper"

class BrowserCheckTest < ActiveSupport::TestCase
  setup do
    @check = BrowserCheck.new(->(_env) { [ 200, {}, [ "page" ] ] }, enabled: true, secret: "test secret")
  end

  def visit(path, query: "item=Water", cookie: nil, dest: "document", ip: "203.0.113.7", method: "GET")
    env = { "REQUEST_METHOD" => method, "PATH_INFO" => path, "QUERY_STRING" => query, "REMOTE_ADDR" => ip }
    env["HTTP_SEC_FETCH_DEST"] = dest if dest
    env["HTTP_COOKIE"] = "#{BrowserCheck::COOKIE}=#{cookie}" if cookie
    status, headers, body = @check.call(env)
    [ status, headers, body.join ]
  end

  test "a filtered page load without the cookie gets the page that sets it and reloads" do
    [ "/map", "/fr/map", "/map/list", "/conditions/list", "/pt-br/conditions/listall", "/", "/es/",
      "/facilities/list", "/fr/about/contact", "/conditions/12/matches", "/facilities/list.pdf" ].each do |path|
      status, headers, body = visit(path)
      assert_equal 200, status
      assert_equal "noindex", headers["x-robots-tag"], path
      assert_includes body, "location.reload()", path
      assert_includes body, @check.token("203.0.113.7", Date.current), path
    end
  end

  test "the cookie for this address from today or yesterday lets the page through" do
    assert_equal "page", visit("/map", cookie: @check.token("203.0.113.7", Date.current)).last
    assert_equal "page", visit("/map", cookie: @check.token("203.0.113.7", Date.current - 1)).last
    assert_includes visit("/map", cookie: @check.token("203.0.113.7", Date.current - 2)).last, "location.reload()"
    assert_includes visit("/map", cookie: @check.token("198.51.100.9", Date.current)).last, "location.reload()"
    assert_includes visit("/map", cookie: "x" * 32).last, "location.reload()"
  end

  test "pages without a query string, tool endpoints, requests a page makes and posts pass" do
    assert_equal "page", visit("/map", query: "").last
    assert_equal "page", visit("/shelters/1", query: "").last
    [ "/api/facilities", "/api/facilities/3", "/mcp", "/up", "/assets/app.css" ].each { |path| assert_equal "page", visit(path).last, path }
    assert_includes visit("/apiary").last, "location.reload()"
    assert_equal "page", visit("/map/facilities", dest: "empty").last
    assert_equal "page", visit("/conditions/list", dest: "empty").last
    assert_equal "page", visit("/conditions/list", method: "POST").last
    assert_includes visit("/conditions/list", dest: nil).last, "location.reload()"
  end

  test "off outside production" do
    check = BrowserCheck.new(->(_env) { [ 200, {}, [ "page" ] ] }, enabled: false, secret: "s")
    assert_equal "page", check.call("REQUEST_METHOD" => "GET", "PATH_INFO" => "/map", "QUERY_STRING" => "a=1").last.join
  end
end
