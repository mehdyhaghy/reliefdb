require "test_helper"

class CloudflareProxyTest < ActionDispatch::IntegrationTest
  test "the visitor address is the one Cloudflare forwards, and a claimed one is ignored without Cloudflare" do
    get "/up", headers: { "X-Forwarded-For" => "203.0.113.7, 172.64.1.2", "REMOTE_ADDR" => "172.30.0.2" }
    assert_equal "203.0.113.7", request.remote_ip

    get "/up", headers: { "X-Forwarded-For" => "203.0.113.7, 198.51.100.9", "REMOTE_ADDR" => "172.30.0.2" }
    assert_equal "198.51.100.9", request.remote_ip
  end
end
