require "test_helper"

class UserControllerTest < ActionDispatch::IntegrationTest
  test "legacy login upgrades credentials and logout clears session" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    assert_redirected_to "/facilities/list"
    assert users(:bob).reload.password_digest.start_with?("$2")
    get edit_user_path(users(:bob))
    assert_response :success
    get logout_user_index_path
    get edit_user_path(users(:bob))
    assert_redirected_to login_user_index_path
  end

  test "invalid credentials do not authenticate or upgrade" do
    post login_user_index_path, params: { user: { login: "bob", password: "wrong" } }
    assert_response :unprocessable_entity
    assert_nil users(:bob).reload.password_digest
    get edit_user_path(users(:bob))
    assert_redirected_to login_user_index_path
  end

  test "signup emails verification without sending the password" do
    assert_difference "User.count", 1 do
      assert_emails 1 do
        post signup_user_index_path, params: { user: {
          login: "newbob", firstname: "New", lastname: "Bob", email: "new@example.com",
          password: "A new password123!", password_confirmation: "A new password123!", priv_admin: true
        } }
      end
    end
    user = User.find_by!(login: "newbob")
    assert_equal 0, user.verified
    refute user.priv_admin
    refute_includes ActionMailer::Base.deliveries.last.body.to_s, "A new password123!"
    get welcome_user_index_path(token: user.generate_token_for(:email_verification))
    assert_response :success
    assert_equal 1, user.reload.verified
  end

  test "invalid signup does not create an account" do
    assert_no_difference "User.count" do
      post signup_user_index_path, params: { user: { login: "x", password: "short", password_confirmation: "wrong" } }
    end
    assert_response :unprocessable_entity
  end

  test "legacy accounts can reset passwords with a single use token" do
    user = users(:bob)
    token = user.password_reset_token
    assert_emails 1 do
      post forgot_password_user_index_path, params: { user: { email: user.email } }
    end
    post change_password_user_index_path, params: { token: token, user: { password: "Replacement123!", password_confirmation: "Replacement123!" } }
    assert_redirected_to login_user_index_path
    assert User.authenticate("bob", "Replacement123!")
    assert_nil User.find_by_password_reset_token(token)
    assert_nil user.reload.salted_password
  end

  test "invalid and expired reset tokens do not change passwords" do
    user = users(:bob)
    token = user.password_reset_token
    travel 31.minutes do
      get change_password_user_index_path(token: token)
      assert_redirected_to login_user_index_path
    end
    post change_password_user_index_path, params: { token: "invalid", user: { password: "Replacement123!" } }
    assert_redirected_to login_user_index_path
    assert_nil user.reload.password_digest
  end

  test "reset rejects weak passwords and mismatched confirmation" do
    token = users(:bob).password_reset_token
    [ [ "short", "short" ], [ "LongEnough123!", "different" ], [ "", "" ] ].each do |password, confirmation|
      post change_password_user_index_path, params: { token: token, user: { password: password, password_confirmation: confirmation } }
      assert_response :unprocessable_entity
      assert_nil users(:bob).reload.password_digest
    end
  end

  test "unknown email gives the same reset response without email" do
    assert_no_emails do
      post forgot_password_user_index_path, params: { user: { email: "missing@example.com" } }
    end
    assert_redirected_to login_user_index_path
    assert_includes flash[:notice], "If that account exists"
  end

  test "profile changes require authentication and cannot grant privileges" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    post edit_user_path(users(:bob)), params: { user: { firstname: "Robert", priv_admin: false } }
    assert_response :success
    assert_equal "Robert", users(:bob).reload.firstname
    assert users(:bob).priv_admin
  end

  test "password reset invalidates an existing session" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    user = users(:bob).reload
    user.change_password("ChangedOutside123!")
    user.save!
    get edit_user_path(user)
    assert_redirected_to login_user_index_path
  end

  test "deactivation prevents login and restoration requires valid link" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    assert_emails 1 do
      post delete_user_index_path
    end
    user = users(:bob).reload
    assert_equal 1, user.deleted
    assert_nil User.authenticate("bob", "atest")
    get restore_deleted_user_index_path(token: "invalid")
    assert_equal 1, user.reload.deleted
    get restore_deleted_user_index_path(token: user.generate_token_for(:account_restore))
    assert_equal 0, user.reload.deleted
    assert User.authenticate("bob", "atest")
  end
  test "public contact page cannot modify user privileges" do
    user = users(:bob)
    user.update_columns(priv_admin: false, priv_write: false)
    get "/about/contact", params: { id: user.id, priv_admin: "1", priv_write: "1", verified: "0" }
    assert_response :success
    refute user.reload.priv_admin
    refute user.priv_write
    assert_equal 1, user.verified
  end
end
