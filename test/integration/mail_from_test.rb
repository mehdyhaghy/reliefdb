require "test_helper"

# Account emails come from the no-reply sender (MAIL_FROM); "email us" links keep the contact address (ADMIN_EMAIL).
class MailFromTest < ActionDispatch::IntegrationTest
  setup do
    @saved = UserSystem::CONFIG.slice(:email_from, :admin_email)
    UserSystem::CONFIG.merge!(email_from: "noreply@example.test", admin_email: "info@example.test")
  end

  teardown { UserSystem::CONFIG.merge!(@saved) }

  test "emails use the sender and pages link to the contact address" do
    assert_equal [ "noreply@example.test" ], UserNotify.forgot_password(users(:bob), "https://example.test/reset").from
    get "/about/help"
    assert_select "a[href='mailto:info@example.test']"
    assert_select "a[href='mailto:noreply@example.test']", count: 0
  end
end
