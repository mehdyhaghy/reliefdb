require "test_helper"

# Admins rewrite the Help page's Entering facilities section and the list guides, per language (bug bash 261019-004).
class PageTextsTest < ActionDispatch::IntegrationTest
  def sign_in
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "an admin edits a section in the page's language and can go back to the original text" do
    get "/about/help"
    assert_select "#entering-facilities h3"
    assert_select "a[href=?]", edit_page_text_path("help_entering"), count: 0

    sign_in
    get "/about/help"
    assert_select "#entering-facilities a[href=?]", edit_page_text_path("help_entering")
    get edit_page_text_path("help_entering")
    assert_response :success
    assert_select "lexxy-editor[value*=?]", "<h3>"

    patch page_text_path("help_entering"), params: { page_text_body: "<h3>Call us first</h3><p>Then add it.</p><script>alert(1)</script>" }
    assert_redirected_to "/about/help#entering-facilities"
    get "/about/help"
    assert_select "#entering-facilities h3", text: "Call us first"
    assert_no_match "<script>alert", response.body
    get "/es/about/help"
    assert_select "#entering-facilities h3", text: "Call us first", count: 0

    patch "/page_texts/help_entering", params: { page_text_body: "<p> </p>" }
    assert_response :unprocessable_content
    delete "/page_texts/help_entering"
    get "/about/help"
    assert_select "#entering-facilities h3", text: "Call us first", count: 0
    assert_equal 0, PageText.count
  end

  test "a guide is editable; others can't edit and unknown sections are not found" do
    sign_in
    patch page_text_path("guide_search"), params: { page_text_body: "<p>Type a city.</p>" }
    assert_redirected_to "/about/help?id=search"
    get "/about/help", params: { id: "search" }
    assert_select ".content-section p", text: "Type a city."
    get edit_page_text_path("nope")
    assert_response :not_found

    users(:bob).update_columns(priv_admin: false)
    get edit_page_text_path("guide_search")
    assert_response :forbidden
    patch page_text_path("guide_search"), params: { page_text_body: "<p>Hacked</p>" }
    assert_response :forbidden
  end
end
