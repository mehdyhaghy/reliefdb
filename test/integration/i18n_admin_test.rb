require "test_helper"
require "tmpdir"

class I18nAdminTest < ActionDispatch::IntegrationTest
  setup do
    users(:bob).update_columns(priv_admin: true)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    @directory = Dir.mktmpdir("relief-backups-i18n")
    @previous_directory = ENV["BACKUP_DIRECTORY"]
    ENV["BACKUP_DIRECTORY"] = @directory
    @previous_factory = AdminController.mailpit_client_factory
    AdminController.mailpit_client_factory = -> { raise MailpitClient::Unavailable, "down" }
  end

  teardown do
    ENV["BACKUP_DIRECTORY"] = @previous_directory
    FileUtils.remove_entry(@directory)
    AdminController.mailpit_client_factory = @previous_factory
  end

  test "admin pages are English only, even for someone who chose Spanish" do
    get root_path(locale: "es")
    assert_equal "es", cookies[:locale]
    get list_admin_index_path
    assert_response :success
    assert_select "html[lang=en]"
    assert_select "h1", "Administration"
    assert_select ".language-picker", count: 0
    get "/es/admin/list"
    assert_response :not_found
  end

  test "an archive action from an admin page answers in English" do
    shelter = Shelter.first
    shelter.archive!(users(:bob))
    post admin_archive_bring_online_path("shelters", shelter)
    follow_redirect!
    assert_match "is back online", response.body
  end

  test "English stays as before" do
    get list_admin_index_path
    assert_select "h1", "Administration"
    assert_select "a.btn", "Manage users"
    get admin_archive_path
    assert_select "h1", "Archive"
    get admin_users_path
    assert_select "p.map-status", /\d+ users/
  end

  test "every admin page renders without missing translations" do
    campaign = Campaign.create!(name: "Prueba", status: "active", started_on: Date.current)
    File.write(File.join(@directory, "database-20261001T020000Z.dump"), "x")
    BackupRequest.create!(kind: "app", requested_by: users(:bob))
    paths = [ list_admin_index_path, admin_archive_path, admin_users_path, edit_admin_user_path(users(:bob)),
              admin_activity_path, edit_admin_settings_path, facility_colors_admin_index_path, data_quality_admin_index_path,
              admin_data_quality_check_path(:needs_attention), admin_backups_path, admin_mail_path, admin_campaigns_path,
              new_admin_campaign_path, edit_admin_campaign_path(campaign), admin_announcements_path, new_admin_announcement_path,
              admin_announcement_path(Announcement.create!(subject: "Prueba", body_html: "<p>Hola</p>")) ]
    paths.each do |path|
      get path
      assert_response :success, path
      assert_no_match(/translation[ _]missing/i, response.body, path)
    end
  end
end
