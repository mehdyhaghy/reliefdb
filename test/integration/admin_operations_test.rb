require "test_helper"
require "tmpdir"

class AdminOperationsTest < ActionDispatch::IntegrationTest
  FakeMailpit = Struct.new(:messages_list, :messages_by_id, :fail) do
    def messages(limit: 50)
      raise MailpitClient::Unavailable, "down" if fail
      messages_list
    end

    def message(id)
      raise MailpitClient::Unavailable, "down" if fail
      messages_by_id[id]
    end
  end

  setup do
    @directory = Dir.mktmpdir("relief-backups-test")
    @previous_directory = ENV["BACKUP_DIRECTORY"]
    ENV["BACKUP_DIRECTORY"] = @directory
    @previous_factory = AdminController.mailpit_client_factory
  end

  teardown do
    ENV["BACKUP_DIRECTORY"] = @previous_directory
    FileUtils.remove_entry(@directory)
    AdminController.mailpit_client_factory = @previous_factory
  end

  test "admin queues an on-demand backup once per kind" do
    sign_in
    assert_difference -> { BackupRequest.count }, 1 do
      post admin_backup_request_path, params: { kind: "database" }
    end
    assert_redirected_to admin_backups_path
    request = BackupRequest.last
    assert_equal [ "database", "queued", users(:bob).id ], [ request.kind, request.status, request.requested_by_id ]
    assert_no_difference -> { BackupRequest.count } do
      post admin_backup_request_path, params: { kind: "database" }
    end
    follow_redirect!
    assert_includes response.body, "already queued or running"
    assert_difference -> { BackupRequest.count }, 1 do
      post admin_backup_request_path, params: { kind: "app" }
    end
    get admin_backups_path
    assert_select ".backup-request-table tbody tr", 2
    assert_select "form[action=?]", admin_backup_request_path, 2
  end

  test "unknown backup kinds are rejected" do
    sign_in
    assert_no_difference -> { BackupRequest.count } do
      post admin_backup_request_path, params: { kind: "everything" }
    end
    assert_redirected_to admin_backups_path
  end

  test "only admins can request backups or read mail" do
    post admin_backup_request_path, params: { kind: "database" }
    assert_response :redirect
    get admin_mail_path
    assert_response :redirect
    users(:bob).update_columns(priv_admin: false)
    sign_in
    assert_no_difference -> { BackupRequest.count } do
      post admin_backup_request_path, params: { kind: "database" }
    end
    get admin_mail_path
    assert_response :forbidden
    assert_no_match(/Sent mail/, response.body)
  end

  test "mail view lists messages and shows text escaped" do
    message = MailpitClient::Message.new(id: "abc123", from: "admin@example.org", to: "<script>x</script>@example.org",
                                         subject: "Verify <b>account</b>", date: Time.zone.parse("2026-10-08 12:00"),
                                         text: "Hello <script>alert(1)</script>", html: "")
    AdminController.mailpit_client_factory = -> { FakeMailpit.new([ message ], { "abc123" => message }, false) }
    sign_in
    get admin_mail_path(id: "abc123")
    assert_response :success
    assert_select ".mail-list li", 1
    assert_select "pre.mail-body", text: /Hello <script>alert\(1\)<\/script>/
    assert_not_includes response.body, "<script>alert(1)</script>"
    assert_not_includes response.body, "<b>account</b>"
  end

  test "html-only mail is shown as plain text" do
    message = MailpitClient::Message.new(id: "h1", from: "a@example.org", to: "b@example.org", subject: "Hi", date: nil,
                                         text: "", html: "<p>Click <a href='https://x'>here</a></p><script>bad()</script>")
    AdminController.mailpit_client_factory = -> { FakeMailpit.new([ message ], { "h1" => message }, false) }
    sign_in
    get admin_mail_path(id: "h1")
    assert_select "pre.mail-body", text: /Click here/
    assert_select ".mail-body a", 0
    assert_select ".mail-body script", 0
  end

  test "mail view handles an unavailable mail server and missing messages" do
    AdminController.mailpit_client_factory = -> { FakeMailpit.new([], {}, true) }
    sign_in
    get admin_mail_path
    assert_response :success
    assert_includes response.body, "not reachable"
    AdminController.mailpit_client_factory = -> { FakeMailpit.new([], {}, false) }
    get admin_mail_path(id: "missing")
    assert_includes response.body, "could not be found"
  end

  test "mailpit client rejects malformed message ids without a request" do
    assert_nil MailpitClient.new(base_url: "http://127.0.0.1:9").message("../../api/v1/info")
  end

  private

  def sign_in
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end
end
