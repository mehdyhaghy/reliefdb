require "test_helper"
require "tmpdir"

class AdminBackupsTest < ActionDispatch::IntegrationTest
  setup do
    @directory = Dir.mktmpdir("relief-backups-test")
    @previous_directory = ENV["BACKUP_DIRECTORY"]
    ENV["BACKUP_DIRECTORY"] = @directory
    @filename = "database-20260915T020000Z.dump"
    File.binwrite(File.join(@directory, @filename), "PGDMP-test")
    File.write(File.join(@directory, "app-20260914T030000Z.tar.gz.partial"), "incomplete")
  end

  teardown do
    ENV["BACKUP_DIRECTORY"] = @previous_directory
    FileUtils.remove_entry(@directory)
  end

  test "admin can list and download only completed backups" do
    sign_in
    get list_admin_index_path
    assert_response :success
    assert_select "a[href=?]", admin_backups_path
    get admin_backups_path
    assert_response :success
    assert_select "a[href=?]", admin_backup_download_path(filename: @filename)
    assert_no_match(/partial/, response.body)
    assert_equal Time.utc(2026, 9, 15, 2), BackupCatalog.new.files.first[:created_at]
    get admin_backup_download_path(filename: @filename)
    assert_response :success
    assert_equal "PGDMP-test", response.body
    assert_match(/attachment/, response.headers["Content-Disposition"])
    assert_match(/no-store/, response.headers["Cache-Control"])
    get admin_backup_download_path(filename: "app-20260914T030000Z.tar.gz.partial")
    assert_response :not_found
  end

  test "anonymous and non-admin users cannot list or download backups" do
    [ admin_backups_path, admin_backup_download_path(filename: @filename) ].each do |path|
      get path
      assert_response :redirect
      assert_no_match(/PGDMP-test/, response.body)
    end
    users(:bob).update_columns(priv_admin: false)
    sign_in
    [ admin_backups_path, admin_backup_download_path(filename: @filename) ].each do |path|
      get path
      assert_response :forbidden
      assert_no_match(/PGDMP-test/, response.body)
    end
  end

  test "downloads only files from the backup listing" do
    File.symlink(File.join(@directory, @filename), File.join(@directory, "database-20260916T020000Z.dump"))
    File.write(File.join(@directory, "database-20260917T020000Z.dump"), "")
    assert_equal [ @filename ], BackupCatalog.new.files.map { |file| file[:name] }
    sign_in
    [ "..%2Fconfig%2Fmaster.key", "%2Fetc%2Fpasswd", "database-20260916T020000Z.dump", "database-20260917T020000Z.dump", "notes.txt" ].each do |name|
      get "/admin/backups/#{name}"
      assert_response :not_found, name
    end
    get admin_backup_download_path(filename: @filename)
    assert_response :success
  end

  private

  def sign_in
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end
end
