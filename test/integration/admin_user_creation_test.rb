require "test_helper"
require "csv"

class AdminUserCreationTest < ActionDispatch::IntegrationTest
  def sign_in(login, password)
    post login_user_index_path, params: { user: { login: login, password: password } }
  end

  def batch_params(**overrides)
    { prefix: "tester", count: 3, name: "", privileges: { priv_read: "1", priv_new_shelters: "1", priv_write: "0", priv_read_sensitive: "0", priv_admin: "0" } }.merge(overrides)
  end

  def created_rows
    css_select("table.created-accounts tbody tr").map { |row| row.css("td").map { |cell| cell.text.strip } }
  end

  test "non-admins cannot open or use the create forms" do
    reader = User.new(login: "plainreader", firstname: "Pat", lastname: "Reader", email: "reader@example.test", verified: 1, deleted: 0, priv_read: true, priv_new_shelters: true)
    reader.change_password("reader-password-123")
    reader.save!
    sign_in("plainreader", "reader-password-123")
    get new_admin_user_path
    assert_response :forbidden
    get new_batch_admin_users_path
    assert_response :forbidden
    assert_no_difference("User.count") do
      post admin_users_path, params: { user: { login: "sneaky", firstname: "S", lastname: "N", priv_admin: "1" } }
      post create_batch_admin_users_path, params: batch_params
    end
    post deactivate_matching_admin_users_path, params: { q: "bob" }
    assert_equal 0, users(:existingbob).reload.deleted
  end

  test "anonymous visitors cannot create users" do
    assert_no_difference("User.count") do
      post admin_users_path, params: { user: { login: "sneaky", firstname: "S", lastname: "N" } }
      post create_batch_admin_users_path, params: batch_params
    end
  end

  test "admin creates a verified user with a generated password shown once" do
    sign_in("bob", "atest")
    get admin_users_path
    assert_select "a[href=?]", new_admin_user_path
    assert_select "a[href=?]", new_batch_admin_users_path
    get new_admin_user_path
    assert_response :success

    assert_difference("User.count", 1) do
      post admin_users_path, params: { user: { login: "Newperson", firstname: "New", lastname: "Person", email: "", password: "",
                                               priv_read: "1", priv_new_shelters: "1", priv_write: "0", priv_read_sensitive: "0", priv_admin: "0" } }
    end
    assert_response :success
    assert_match "no-store", response.headers["Cache-Control"]
    user = User.find_by!(login: "newperson")
    assert_equal 1, user.verified
    assert_equal "newperson@users.invalid", user.email
    assert user.placeholder_email?
    assert user.priv_new_shelters
    assert_not user.priv_admin
    password = created_rows.first.last
    assert_operator password.length, :>=, 12
    assert user.authenticate(password)
    assert_not_includes user.attributes.values.map(&:to_s), password
    assert_no_emails

    get admin_users_path, params: { q: "newperson" }
    assert_select "table.users-table td", text: "No email"

    reset!
    sign_in("newperson", password)
    get root_path
    assert_select ".signed-in-as", text: /New/
  end

  test "admin creates a user with a typed password and a real email" do
    sign_in("bob", "atest")
    post admin_users_path, params: { user: { login: "typed", firstname: "Ty", lastname: "Ped", email: "typed@example.test", password: "a-typed-password-1",
                                             priv_read: "1", priv_write: "0", priv_new_shelters: "0", priv_read_sensitive: "0", priv_admin: "0" } }
    user = User.find_by!(login: "typed")
    assert_redirected_to edit_admin_user_path(user)
    assert_equal "typed@example.test", user.email
    assert user.authenticate("a-typed-password-1")
    follow_redirect!
    assert_no_match "a-typed-password-1", response.body
  end

  test "invalid new users show errors and keep the email blank" do
    sign_in("bob", "atest")
    assert_no_difference("User.count") do
      post admin_users_path, params: { user: { login: "bob", firstname: "", lastname: "X", email: "", password: "short" } }
    end
    assert_response :unprocessable_entity
    assert_select ".form-errors li", minimum: 2
    assert_select "input[name='user[email]']:not([value])"
  end

  test "batch creates numbered testers, skips taken logins and offers a CSV" do
    sign_in("bob", "atest")
    existing = User.new(login: "tester02", firstname: "Old", lastname: "Tester", email: "old@example.test", verified: 1, deleted: 0)
    existing.change_password("old-tester-password")
    existing.save!

    get new_batch_admin_users_path
    assert_response :success
    assert_select "input[type=checkbox][name='privileges[priv_new_shelters]'][checked]"
    assert_select "input[type=checkbox][name='privileges[priv_admin]']:not([checked])"

    assert_difference("User.count", 3) do
      post create_batch_admin_users_path, params: batch_params
    end
    assert_response :success
    assert_match "no-store", response.headers["Cache-Control"]
    rows = created_rows
    assert_equal %w[tester01 tester03 tester04], rows.map(&:first)
    rows.each do |login, _name, password|
      user = User.find_by!(login:)
      assert_equal 1, user.verified
      assert user.priv_read && user.priv_new_shelters
      assert_not user.priv_write || user.priv_admin
      assert_operator password.length, :>=, 12
      assert user.authenticate(password)
    end
    assert_equal "Old", existing.reload.firstname

    link = css_select("a[download='tester-accounts.csv']").first
    csv = CSV.parse(CGI.unescape(link["href"].delete_prefix("data:text/csv;charset=utf-8,")), headers: true)
    assert_equal rows.map(&:first), csv.map { |row| row["login"] }
    assert_equal rows.map(&:last), csv.map { |row| row["password"] }
    assert_equal "Tester 01", csv.first["name"]
  end

  test "batch rejects a bad prefix or count" do
    sign_in("bob", "atest")
    assert_no_difference("User.count") do
      post create_batch_admin_users_path, params: batch_params(prefix: "bad prefix!")
      assert_response :unprocessable_entity
      post create_batch_admin_users_path, params: batch_params(count: 51)
      assert_response :unprocessable_entity
    end
    assert_select ".form-errors", text: /1 to 50/
  end

  test "passwords never reach the log" do
    sign_in("bob", "atest")
    log = StringIO.new
    previous = Rails.logger
    Rails.logger = ActiveSupport::Logger.new(log)
    ActionController::Base.logger = Rails.logger
    begin
      post create_batch_admin_users_path, params: batch_params(count: 2)
      post admin_users_path, params: { user: { login: "logcheck", firstname: "L", lastname: "C", password: "typed-secret-password" } }
    ensure
      Rails.logger = previous
      ActionController::Base.logger = previous
    end
    passwords = created_rows.map(&:last)
    assert_equal 2, User.where(login: %w[tester01 tester02]).count
    passwords.each { |password| assert_no_match password, log.string }
    assert_no_match "typed-secret-password", log.string
  end

  test "admins can find a batch and deactivate it, sparing admins and themselves" do
    sign_in("bob", "atest")
    post create_batch_admin_users_path, params: batch_params(count: 2)
    get admin_users_path, params: { q: "tester" }
    assert_select "table.users-table tbody tr", 2
    assert_select "form.bulk-actions button", text: "Deactivate 2 matching accounts"
    post deactivate_matching_admin_users_path, params: { q: "tester" }
    assert_redirected_to admin_users_path(q: "tester")
    assert_equal [ 1, 1 ], User.where(login: %w[tester01 tester02]).order(:login).pluck(:deleted)
    assert_nil User.authenticate("tester01", "anything-at-all")

    post deactivate_matching_admin_users_path, params: { q: "bob" }
    assert_equal 0, users(:bob).reload.deleted
    assert_equal 0, users(:existingbob).reload.deleted
  end
end
