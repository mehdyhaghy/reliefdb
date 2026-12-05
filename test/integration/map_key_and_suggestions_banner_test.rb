require "test_helper"

class MapKeyAndSuggestionsBannerTest < ActionDispatch::IntegrationTest
  def sign_in = post(login_user_index_path, params: { user: { login: "bob", password: "atest" } })

  test "maps have a key to the pin colors (bug bash 261017-002)" do
    get "/facilities/list"
    assert_select ".list-map-box .map-status-key li", text: /Open/
    assert_select ".map-status-key li", text: /Closed/, count: 0
    get map_path
    assert_select ".map-canvas-box .map-status-key li", text: /Standby/
  end

  test "admins see waiting suggestions after signing in and can hide the notice (bug bash 261016-010)" do
    OrgSuggestion.pending.delete_all
    OrgSuggestion.create!(kind: "organization", name: "Food Pantry", status: "new")
    get "/facilities/list"
    assert_select ".suggestions-banner", count: 0, message: "visitors never see it"

    sign_in
    get "/facilities/list"
    assert_select ".suggestions-banner", text: /1 new suggestion is waiting/
    post dismiss_notice_admin_suggestions_path, params: { count: 1 }
    get "/facilities/list"
    assert_select ".suggestions-banner", count: 0
    OrgSuggestion.create!(kind: "feedback", details: "Nice site", status: "new")
    get "/facilities/list"
    assert_select ".suggestions-banner", text: /2 new suggestions are waiting/
  end

  test "the page checks for new suggestions without a reload (bug bash 261017-012)" do
    get notice_admin_suggestions_path
    assert_response :no_content
    sign_in
    get "/facilities/list"
    assert_select "[data-controller=suggestions-banner][data-suggestions-banner-url-value=?]", notice_admin_suggestions_path
    get notice_admin_suggestions_path
    assert_response :success
    assert_select ".suggestions-banner", count: 0
    OrgSuggestion.create!(kind: "organization", name: "Food Bank", status: "new")
    get notice_admin_suggestions_path
    assert_select ".suggestions-banner", text: /1 new suggestion is waiting/
    assert_not_includes response.body, "<html", "just the banner, no layout"
  end
end
