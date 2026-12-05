require "test_helper"

class QuickControllerTest < ActionDispatch::IntegrationTest
  test "quick start is reachable" do
    get "/quick/start"
    assert_response :success
    assert_select "html"
  end
end
