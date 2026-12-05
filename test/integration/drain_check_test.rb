require "test_helper"

class DrainCheckTest < ActionDispatch::IntegrationTest
  test "up reports draining while the flag file exists and responses carry no X-Runtime" do
    get "/up"
    assert_response :success
    assert_nil response.headers["X-Runtime"]

    app = DrainCheck.new(->(_env) { [ 200, {}, [ "ok" ] ] }, flag: Rails.root.join("tmp", "test-draining").to_s)
    FileUtils.touch(Rails.root.join("tmp", "test-draining"))
    assert_equal 503, app.call("PATH_INFO" => "/up").first
    assert_equal 200, app.call("PATH_INFO" => "/").first
  ensure
    FileUtils.rm_f(Rails.root.join("tmp", "test-draining"))
  end
end
