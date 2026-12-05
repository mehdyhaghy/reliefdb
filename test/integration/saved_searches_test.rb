require "test_helper"

class SavedSearchesTest < ActionDispatch::IntegrationTest
  test "visitors are asked to log in instead of getting an error" do
    get "/searches/new"
    assert_redirected_to "/user/login"
    follow_redirect!
    assert_response :success
  end
end
