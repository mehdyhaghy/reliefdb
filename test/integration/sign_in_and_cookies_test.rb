require "test_helper"

# "Keep me signed in" and the cookie notice (bug bash 261016-018).
class SignInAndCookiesTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.new(login: "keeper", firstname: "Kim", lastname: "Keeper", email: "keeper@example.test",
                     verified: 1, deleted: 0, priv_read: true, priv_write: false, priv_admin: false)
    @user.change_password("keeper-password-123")
    @user.save!(validate: false)
  end

  def sign_in(remember: nil)
    post login_user_index_path, params: { user: { login: "keeper", password: "keeper-password-123" }, remember_me: remember }.compact
  end

  def signed_in? = (get(root_path) && css_select(".signed-in-as").any?)

  test "the login form offers to keep you signed in, in both languages" do
    get login_user_index_path
    assert_select "label.checkbox-row input[type=checkbox][name=remember_me]"
    assert_select "label.checkbox-row", text: /Keep me signed in for 7 days/
    get login_user_index_path(locale: "es")
    assert_select "label.checkbox-row", text: /Mantener la sesión iniciada 7 días/
  end

  test "without the box the session ends after 30 idle minutes" do
    sign_in
    assert_no_match(/expires=/i, response.headers["Set-Cookie"].to_s[/_reliefdb_session_id=[^\n]*/].to_s)
    travel 31.minutes do
      assert_not signed_in?
    end
  end

  test "with the box the session lasts 7 days of idle time and the cookie outlives the browser" do
    sign_in(remember: "1")
    assert_match(/expires=/i, response.headers["Set-Cookie"].to_s[/_reliefdb_session_id=[^\n]*/].to_s)
    travel 6.days do
      assert signed_in?
    end
    travel 14.days do
      assert_not signed_in?
    end
  end

  def set_cookie_header(name) = Array(response.headers["Set-Cookie"]).join("\n").split("\n").find { |line| line.start_with?("#{name}=") }.to_s

  test "the banner asks once, with Accept and Reject side by side, in both languages" do
    get root_path
    assert_select "section.cookie-banner", text: /We use essential cookies to make this site work/
    assert_select "section.cookie-banner form[action=?] button[name=choice]", cookie_choice_path, count: 2
    assert_select "section.cookie-banner button[value=accept]", "Accept"
    assert_select "section.cookie-banner button[value=reject]", "Reject"
    assert_select "section.cookie-banner a[href=?]", cookie_policy_path, "View cookies"
    get root_path(locale: "es")
    assert_select "section.cookie-banner button[value=reject]", "Rechazar"

    post cookie_choice_path, params: { choice: "reject", return_to: "/campaigns" }
    assert_redirected_to "/campaigns"
    assert_equal "rejected", cookies[:cookie_consent]
    get root_path
    assert_select "section.cookie-banner", count: 0
  end

  test "without consent the language lasts only for the visit; with consent for a year" do
    get root_path(locale: "es")
    assert_no_match(/expires=/i, set_cookie_header("locale"))
    post cookie_choice_path, params: { choice: "accept" }
    assert_match(/expires=/i, set_cookie_header("locale"))
    assert_equal "es", cookies[:locale]
    post cookie_choice_path, params: { choice: "reject" }
    assert_no_match(/expires=/i, set_cookie_header("locale"))
  end

  test "no staff cookie is set, and an old one is removed" do
    @user.update_columns(priv_write: true)
    cookies[:relief_staff] = "1"
    sign_in
    post cookie_choice_path, params: { choice: "accept" }
    get root_path
    assert_empty cookies[:relief_staff].to_s
  end

  test "the Cookies page lists the cookies and changes the choice" do
    get cookie_policy_path
    assert_select "h1", "Cookies"
    assert_select "table.cookie-table code", text: "_reliefdb_session_id"
    assert_select "table.cookie-table code", text: "locale"
    assert_select "section.cookie-banner", count: 0
    assert_select "#choice", text: /haven't chosen yet/
    post cookie_choice_path, params: { choice: "accept", return_to: "https://evil.example/" }
    assert_redirected_to cookie_policy_path
    follow_redirect!
    assert_select "#choice", text: /You accepted optional cookies/
    assert_select "footer a[href=?]", cookie_policy_path, "Cookies"
  end
end
