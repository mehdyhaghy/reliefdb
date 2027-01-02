require "test_helper"

# Email preferences: per-type choices, "turn off all email", the token link from an email and the
# one-click unsubscribe that mail programs send (RFC 8058).
class EmailPreferencesTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:bob)
    @user.update_columns(verified: 1, deleted: 0)
    @token = @user.generate_token_for(:email_preferences)
  end

  test "announcements are on by default and the receiving scope follows each user's choice" do
    assert @user.wants_email?(:announcements)
    assert_includes User.receiving_email(:announcements), @user

    @user.update_email_preferences(kinds: { "announcements" => "0" })
    assert_not @user.wants_email?(:announcements)
    assert_not_includes User.receiving_email(:announcements), @user

    @user.update_email_preferences(kinds: { "announcements" => "1" })
    assert_includes User.receiving_email(:announcements), @user

    @user.update_email_preferences(all_off: "1")
    assert_not @user.wants_email?(:announcements)
    assert @user.email_choice(:announcements), "the type's own setting is kept"
    assert_not_includes User.receiving_email(:announcements), @user

    @user.update_columns(emails_off_at: nil, verified: 0)
    assert_not_includes User.receiving_email(:announcements), @user, "unverified accounts get no email"
  end

  test "the link from an email opens the preferences without signing in and saves them" do
    get email_preferences_path(token: @token)
    assert_response :success
    assert_select "h1", "Email preferences"
    assert_select "input[type=checkbox][name='email[announcements]'][checked]"

    patch email_preferences_path(token: @token), params: { email: { announcements: "0", all_off: "0" } }
    assert_redirected_to email_preferences_path(token: @token)
    assert_not @user.reload.wants_email?(:announcements)
    follow_redirect!
    assert_select "input[type=checkbox][name='email[announcements]']:not([checked])"
  end

  test "a wrong or old link shows a sign-in message" do
    get email_preferences_path(token: "not-a-token")
    assert_response :not_found
    assert_select "h1", "This link is not valid"
    @user.update_columns(deleted: 1)
    get email_preferences_path(token: @token)
    assert_response :not_found
  end

  test "one-click unsubscribe turns off that type with a POST, and a GET only shows the page" do
    head email_unsubscribe_path(token: @token) # mail scanners check links this way
    assert_response :redirect
    assert_nil User.find_by_token_for(:email_preferences, @token).emails_off_at
    get email_unsubscribe_path(token: @token, kind: "announcements")
    assert_redirected_to email_preferences_path(token: @token)
    assert @user.reload.wants_email?(:announcements)

    post email_unsubscribe_path(token: @token, kind: "announcements"), params: "List-Unsubscribe=One-Click",
      headers: { "Content-Type" => "application/x-www-form-urlencoded" }
    assert_response :ok
    assert_not @user.reload.wants_email?(:announcements)
    assert_nil @user.emails_off_at

    post email_unsubscribe_path(token: @token)
    assert_response :ok
    assert @user.reload.emails_off_at

    post email_unsubscribe_path(token: "not-a-token")
    assert_response :not_found
  end

  test "the account page shows and saves the email choices" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get edit_user_path(@user)
    assert_select "fieldset.email-preferences input[name='email[announcements]'][checked]"
    post edit_user_path(@user), params: { user: { firstname: @user.firstname }, email: { announcements: "1", all_off: "1" } }
    assert_response :success
    assert @user.reload.emails_off_at
    assert_select "input[name='email[all_off]'][checked]"
  end
end
