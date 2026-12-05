require "test_helper"

# Mailjet's reports: an unsubscribe from the mail program's button, a spam report or a hard bounce
# turns off all but account emails for that person; other events and the other site's emails
# change nothing, and a wrong secret gets 404.
class MailjetEventsTest < ActionDispatch::IntegrationTest
  SECRET = "s" * 40

  setup do
    @user = users(:bob)
    @user.update_columns(email: "Bob@Example.com", emails_off_at: nil, verified: 1, deleted: 0)
    @previous = ENV["MAILJET_EVENTS_SECRET"]
    ENV["MAILJET_EVENTS_SECRET"] = SECRET
  end

  teardown { ENV["MAILJET_EVENTS_SECRET"] = @previous }

  def report(events, secret: SECRET)
    post "/mailjet/events/#{secret}", params: events.to_json, headers: { "Content-Type" => "application/json" }
  end

  test "an unsubscribe from Mailjet's button turns off the person's emails here" do
    report([ { event: "unsub", email: "bob@example.com", CustomID: "reliefdb-announcement-4" } ])
    assert_response :ok
    assert @user.reload.emails_off_at
    assert_not_includes User.receiving_email(:announcements), @user
  end

  test "spam reports and hard bounces count too; soft bounces, opens and the other site's emails don't" do
    report({ event: "open", email: "bob@example.com" })
    report({ event: "bounce", email: "bob@example.com", hard_bounce: false })
    report({ event: "unsub", email: "bob@example.com", CustomID: "other-site-order-7" })
    assert_nil @user.reload.emails_off_at

    report({ event: "bounce", email: "bob@example.com", hard_bounce: true, CustomID: "reliefdb" })
    assert @user.reload.emails_off_at
    @user.update_columns(emails_off_at: nil)
    report({ event: "spam", email: "BOB@example.com" })
    assert @user.reload.emails_off_at
  end

  test "a wrong or missing secret is not found, and bad JSON is refused" do
    report([ { event: "unsub", email: "bob@example.com" } ], secret: "x" * 40)
    assert_response :not_found
    assert_nil @user.reload.emails_off_at
    ENV["MAILJET_EVENTS_SECRET"] = ""
    report([ { event: "unsub", email: "bob@example.com" } ], secret: "x" * 40)
    assert_response :not_found
    ENV["MAILJET_EVENTS_SECRET"] = SECRET
    post "/mailjet/events/#{SECRET}", params: "{not json", headers: { "Content-Type" => "text/plain" }
    assert_response :bad_request
  end

  test "our emails are marked so Mailjet's reports can tell them from the other site's" do
    url = "https://example.com/x"
    assert_equal "reliefdb", UserNotify.forgot_password(@user, url).message["X-MJ-CustomID"].value
    a = Announcement.create!(subject: "Hi", body_html: "<p>Hi</p>")
    assert_equal "reliefdb-announcement-#{a.id}", AnnouncementMailer.with(announcement: a, user: @user).announcement.message["X-MJ-CustomID"].value
  end
end
