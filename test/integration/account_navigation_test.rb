require "test_helper"

class AccountNavigationTest < ActionDispatch::IntegrationTest
  test "public pages expose login and signup outside the collapsed menu" do
    [ root_path, "/conditions/listall", "/items/list", "/about", login_user_index_path, signup_user_index_path ].each do |path|
      get path
      assert_response :success
      assert_select "header nav.guest-account-links a[href^=?]", login_user_index_path, text: "Log in"
      assert_select "header nav.guest-account-links a[href=?]", signup_user_index_path, text: "Sign up"
      assert_select "header details .guest-account-links", count: 0
    end
  end

  test "signed in users keep account and logout actions" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get root_path
    assert_select ".guest-account-links", count: 0
    assert_select "header a[href=?]", "/user/#{users(:bob).id}/edit"
    assert_select "header a[href^='/user/logout']"
  end
end
