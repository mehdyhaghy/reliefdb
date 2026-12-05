require "test_helper"

class CanonicalHostTest < ActiveSupport::TestCase
  setup do
    @app = CanonicalHost.new(->(_env) { [ 200, {}, [ "ok" ] ] },
      origin: "https://reliefdb.org/", aliases: [ "www.reliefdb.org", "old.example.org" ])
  end

  test "alias hosts redirect to the same path and query on the canonical origin" do
    status, headers, = @app.call(Rack::MockRequest.env_for("https://WWW.reliefdb.org/es/shelter/list?q=food"))
    assert_equal 308, status
    assert_equal "https://reliefdb.org/es/shelter/list?q=food", headers["location"]

    status, headers, = @app.call(Rack::MockRequest.env_for("https://old.example.org/"))
    assert_equal 308, status
    assert_equal "https://reliefdb.org/", headers["location"]
  end

  test "the canonical host is served" do
    assert_equal 200, @app.call(Rack::MockRequest.env_for("https://reliefdb.org/mcp")).first
  end

  test "aliases come from a comma separated list" do
    assert_equal [ "www.a.org", "b.org" ], CanonicalHost.aliases(" www.a.org, b.org ,")
    assert_empty CanonicalHost.aliases(nil)
  end
end
