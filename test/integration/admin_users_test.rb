require "test_helper"

class AdminUsersTest < ActionDispatch::IntegrationTest
  setup do
    @admin = users(:bob)
    @reader = User.new(login: "plainreader", firstname: "Pat", lastname: "Reader", email: "reader@example.test",
                       verified: 1, deleted: 0, priv_read: true, priv_write: false, priv_admin: false)
    @reader.change_password("reader-password-123")
    @reader.save!(validate: false)
  end

  def sign_in(login, password)
    post login_user_index_path, params: { user: { login: login, password: password } }
  end

  test "anonymous visitors are sent to login" do
    get admin_users_path
    assert_redirected_to controller: "/user", action: "login"
    patch admin_user_path(@reader), params: { user: { priv_admin: "1" } }
    assert_not @reader.reload.priv_admin
  end

  test "non-admin users are denied" do
    sign_in("plainreader", "reader-password-123")
    get root_path
    assert_select ".signed-in-as", text: /Pat/
    get admin_users_path
    assert_response :forbidden
    patch admin_user_path(@reader), params: { user: { priv_admin: "1" } }
    assert_not @reader.reload.priv_admin
    post add_facility_admin_user_path(@reader), params: { shelter_id: Shelter.first.id }
    assert_empty @reader.reload.shelters
  end

  test "admins can list, search and filter users" do
    sign_in("bob", "atest")
    get list_admin_index_path
    assert_select "a[href=?]", admin_users_path, text: "Manage users"
    get admin_users_path
    assert_response :success
    assert_select "table.users-table td", text: "plainreader"
    get admin_users_path, params: { q: "reader@example" }
    assert_select "table.users-table tbody tr", 1
    get admin_users_path, params: { status: "deleted" }
    assert_select "table.users-table", 0
    assert_select "p", text: "No users match this search."
  end

  test "admins can sort users by column with blanks last" do
    @reader.update_columns(logged_in_at: 2.days.ago, created_at: 1.day.ago)
    users(:existingbob).update_columns(logged_in_at: 1.hour.ago, created_at: 3.days.ago)
    User.where.not(id: [ @reader.id, users(:existingbob).id ]).update_all(logged_in_at: nil, created_at: 1.year.ago)
    users(:longbob).shelters << Shelter.first
    sign_in("bob", "atest")
    # Signing in records bob's own last login; blank it again so only the two above have one.
    users(:bob).update_columns(logged_in_at: nil)
    logins = -> { css_select("table.users-table tbody tr td:first-child").map { |cell| cell.text.strip } }

    get admin_users_path
    assert_select "th[aria-sort=ascending] a", text: "Login"
    assert_equal logins.call.sort, logins.call

    get admin_users_path, params: { sort: "last_login" }
    assert_select "th[aria-sort=descending] a", text: "Last login"
    assert_equal %w[existingbob plainreader], logins.call.first(2)
    get admin_users_path, params: { sort: "last_login", dir: "asc" }
    assert_equal %w[plainreader existingbob], logins.call.first(2)
    assert_equal "Never", css_select("table.users-table tbody tr").last.css("td")[6].text.strip

    get admin_users_path, params: { sort: "facilities" }
    assert_equal "longbob", logins.call.first
    get admin_users_path, params: { sort: "created", dir: "desc" }
    assert_equal "plainreader", logins.call.first
    get admin_users_path, params: { sort: "login", dir: "desc" }
    assert_equal logins.call.sort.reverse, logins.call

    get admin_users_path, params: { sort: "email", q: "bob", status: "verified" }
    assert_select "th[aria-sort=ascending] a[href*='dir=desc'][href*='q=bob'][href*='status=verified']", text: "Email"
    assert logins.call.all? { |login| login.include?("bob") }
    assert_select "form[role=search] input[type=hidden][name=sort][value=email]"

    get admin_users_path, params: { sort: "password_digest; DROP TABLE users", dir: "sideways" }
    assert_response :success
    assert_select "th[aria-sort=ascending] a", text: "Login"
  end

  test "admins can update privileges and account flags" do
    sign_in("bob", "atest")
    patch admin_user_path(@reader), params: { user: { priv_read: "1", priv_write: "1", priv_new_shelters: "0",
                                                      priv_read_sensitive: "1", priv_admin: "0", verified: "1", deleted: "1" } }
    assert_redirected_to edit_admin_user_path(@reader)
    @reader.reload
    assert @reader.priv_write
    assert @reader.priv_read_sensitive
    assert_equal 1, @reader.deleted
    follow_redirect!
    assert_select "[role=status], .toast-content", text: /Saved changes for plainreader/
  end

  test "password data cannot be changed through the admin form" do
    sign_in("bob", "atest")
    digest = @reader.password_digest
    patch admin_user_path(@reader), params: { user: { priv_read: "1", password_digest: "x", salted_password: "y" } }
    assert_equal digest, @reader.reload.password_digest
    get edit_admin_user_path(@reader)
    assert_no_match(/password_digest|salted_password/, response.body)
  end

  test "admins cannot remove their own admin access or deactivate themselves" do
    sign_in("bob", "atest")
    patch admin_user_path(@admin), params: { user: { priv_admin: "0" } }
    assert @admin.reload.priv_admin
    patch admin_user_path(@admin), params: { user: { priv_admin: "1", deleted: "1" } }
    assert_equal 0, @admin.reload.deleted
    follow_redirect!
    assert_match "You cannot remove your own admin access", response.body
  end

  test "admins can add and remove facility memberships" do
    sign_in("bob", "atest")
    shelter = Shelter.first
    get edit_admin_user_path(@reader), params: { facility_query: shelter.name.first(6) }
    assert_select "form[action=?]", add_facility_admin_user_path(@reader, shelter_id: shelter.id)
    post add_facility_admin_user_path(@reader), params: { shelter_id: shelter.id }
    assert_includes @reader.reload.shelters, shelter
    get edit_admin_user_path(@reader)
    assert_select "form[action=?] [data-controller=confirm]", remove_facility_admin_user_path(@reader, shelter_id: shelter.id)
    delete remove_facility_admin_user_path(@reader), params: { shelter_id: shelter.id }
    assert_not_includes @reader.reload.shelters, shelter
  end

  test "signing in records the last login shown in Admin › Users" do
    users(:bob).update_columns(logged_in_at: nil)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    assert_in_delta Time.current, users(:bob).reload.logged_in_at, 1.minute
  end

  test "admins download the users list as Excel, without placeholder addresses" do
    users(:existingbob).update_columns(email: User.placeholder_email("existingbob"))
    get export_admin_users_path
    assert_response :redirect
    sign_in("bob", "atest")
    get admin_users_path
    assert_select "a[href^='/admin/users/export']", text: /Download XLSX/
    get export_admin_users_path
    assert_response :success
    assert_equal Mime[:xlsx].to_s, response.media_type
    zip = Zip::File.open_buffer(StringIO.new(response.body))
    sheet = zip.read("xl/worksheets/sheet1.xml") + (zip.find_entry("xl/sharedStrings.xml") ? zip.read("xl/sharedStrings.xml") : "")
    assert_includes sheet, "bob"
    assert_not_includes sheet, User::PLACEHOLDER_EMAIL_DOMAIN
  end

  test "admins email a password reset link but never set a password" do
    sign_in("bob", "atest")
    get edit_admin_user_path(@reader)
    assert_select "input[type=password]", count: 0
    assert_select "form[action=?] button", send_password_reset_admin_user_path(@reader), text: "Send password reset link"
    digest = @reader.reload.attributes.slice("password_digest", "salt")
    assert_emails 1 do
      post send_password_reset_admin_user_path(@reader)
    end
    assert_redirected_to edit_admin_user_path(@reader)
    assert_equal [ "reader@example.test" ], ActionMailer::Base.deliveries.last.to
    assert_match %r{change_password\?token=}, ActionMailer::Base.deliveries.last.body.encoded
    assert_equal digest, @reader.reload.attributes.slice("password_digest", "salt")

    @reader.update_columns(email: "")
    assert_no_emails { post send_password_reset_admin_user_path(@reader) }
    get edit_admin_user_path(@reader)
    assert_select "form[action=?]", send_password_reset_admin_user_path(@reader), count: 0
  end

  test "non-admins cannot send reset links" do
    sign_in("plainreader", "reader-password-123")
    assert_no_emails { post send_password_reset_admin_user_path(users(:bob)) }
    assert_response :forbidden
  end

  test "admins can fix a user's name and email, and each change is logged" do
    sign_in("bob", "atest")
    patch update_profile_admin_user_path(@reader), params: { user: { firstname: "Patricia", lastname: "Reader", email: " New@Example.test " } }
    assert_redirected_to edit_admin_user_path(@reader)
    @reader.reload
    assert_equal [ "Patricia", "New@Example.test" ], [ @reader.firstname, @reader.email ]
    entry = History.where(objtype: "User", objid: @reader.id).sole
    assert_equal @admin.id, entry.updated_by_id
    assert_includes entry.update_desc, "<b>First name:</b> Pat → Patricia"
    assert_includes entry.update_desc, "<b>Email:</b> reader@example.test → New@Example.test"
    get edit_admin_user_path(@reader)
    assert_select ".history-desc", text: /First name: Pat → Patricia/

    patch update_profile_admin_user_path(@reader), params: { user: { firstname: "Patricia", lastname: "Reader", email: @admin.email.upcase } }
    assert_equal "New@Example.test", @reader.reload.email, "another account's email is refused"
    patch update_profile_admin_user_path(@reader), params: { user: { firstname: "", lastname: "Reader", email: "not-an-email" } }
    assert_equal "Patricia", @reader.reload.firstname
    patch update_profile_admin_user_path(@reader), params: { user: { firstname: "Patricia", lastname: "Reader", email: "" } }
    assert @reader.reload.placeholder_email?, "a blank email gives a placeholder address"
    assert_includes History.where(objtype: "User", objid: @reader.id).order(:id).last.update_desc, "New@Example.test → (no email)"
    assert_equal 2, History.where(objtype: "User", objid: @reader.id).count, "refused changes are not logged"
  end

  test "non-admins cannot change a user's name or email" do
    sign_in("plainreader", "reader-password-123")
    patch update_profile_admin_user_path(@reader), params: { user: { firstname: "Hacked", lastname: "Reader", email: "x@example.test" } }
    assert_response :forbidden
    assert_equal "Pat", @reader.reload.firstname
  end

  test "privilege and account changes are logged too" do
    sign_in("bob", "atest")
    patch admin_user_path(@reader), params: { user: { priv_read: "1", priv_write: "1", priv_new_shelters: "0", priv_read_sensitive: "0", priv_admin: "0", verified: "1", deleted: "0" } }
    desc = History.where(objtype: "User", objid: @reader.id).sole.update_desc
    assert_includes desc, "<b>Write:</b> No → Yes"
    assert_not_includes desc, "Read:", "unchanged fields are left out"
    patch admin_user_path(@reader), params: { user: { priv_read: "1", priv_write: "1", priv_new_shelters: "0", priv_read_sensitive: "0", priv_admin: "0", verified: "1", deleted: "0" } }
    assert_equal 1, History.where(objtype: "User", objid: @reader.id).count, "saving without changes logs nothing"

    post deactivate_matching_admin_users_path, params: { q: "plainreader" }
    assert_equal 1, @reader.reload.deleted
    assert_includes History.where(objtype: "User", objid: @reader.id).order(:id).last.update_desc, "<b>Deactivated:</b> No → Yes"
  end
end
