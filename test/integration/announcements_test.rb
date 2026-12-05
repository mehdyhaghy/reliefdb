require "test_helper"

# Admin › Announcements: writing, testing and sending emails to groups of users, within the daily
# limit, with the unsubscribe headers and an English footer.
class AnnouncementsTest < ActionDispatch::IntegrationTest
  setup do
    ActionMailer::Base.deliveries.clear
    @admin = users(:bob)
    @admin.update_columns(priv_admin: true, priv_write: false, verified: 1, deleted: 0, email: "bob@example.com")
    User.where.not(id: @admin.id).update_all(verified: 0)
    @readers = 3.times.map do |i|
      User.create!(login: "reader#{i}", email: "reader#{i}@example.com", firstname: "R", lastname: "#{i}",
                   password: "Reader-pass-#{i}1!", password_confirmation: "Reader-pass-#{i}1!").tap { |u| u.update_columns(verified: 1, deleted: 0, priv_admin: false, priv_write: false) }
    end
    SiteSetting.instance.update!(email_daily_limit: 150)
  end

  def sign_in_admin = post(login_user_index_path, params: { user: { login: "bob", password: "atest" } })

  def announcement(**attrs)
    Announcement.create!({ subject: "Flood update", body_html: "<p>Hello <strong>all</strong></p>", created_by: @admin }.merge(attrs))
  end

  test "the body keeps formatting and links but loses scripts, styles and images" do
    a = announcement(body_html: %(<h2>News</h2><p onclick="x()">Hi <a href="https://example.org" style="color:red">site</a><script>alert(1)</script><img src="x.png"></p><ul><li>One</li></ul>))
    assert_equal %(<h2>News</h2><p>Hi <a href="https://example.org">site</a></p><ul><li>One</li></ul>), a.body_html
    assert_equal "News\n\nHi site (https://example.org)\n\n- One", a.body_text
    assert_not Announcement.new(subject: "x", body_html: "<p> </p>").valid?
  end

  test "the audience follows role, sign-in and each person's email choice" do
    @readers[0].update_columns(priv_write: true, logged_in_at: 10.days.ago)
    @readers[1].update_email_preferences(kinds: { "announcements" => false })
    assert_equal [ @admin.id, @readers[0].id, @readers[2].id ].sort, Announcement.audience_users({}).ids.sort
    assert_equal [ @admin.id ], Announcement.audience_users(role: "admins").ids
    assert_equal [ @readers[0].id ], Announcement.audience_users(role: "editors").ids
    assert_equal [ @readers[0].id ], Announcement.audience_users(signed_in_days: "30").ids
    assert_equal({ "role" => "all" }, Announcement.clean_audience(role: "hackers", signed_in_days: "7", places: [ "", "x'; drop" ], campaign_id: "0"))
  end

  test "people are picked by where their facilities are or the campaign they take part in" do
    ms = shelters(:first_shelter).tap { |s| s.update_columns(country: "US", state: "MS") }
    ht = shelters(:another_shelter).tap { |s| s.update_columns(country: "ht", state: "") }
    @readers[0].shelters << ms
    @readers[1].shelters << ms
    @readers[1].shelters << ht
    @readers[2].shelters << ht
    campaign = Campaign.create!(name: "Haiti Relief", status: "active")
    campaign.memberships.create!(shelter: ht)

    assert_equal [ @readers[0].id, @readers[1].id ].sort, Announcement.audience_users(places: [ "US|MS" ]).ids.sort
    assert_equal [ @readers[0].id, @readers[1].id ].sort, Announcement.audience_users(places: [ "us" ]).ids.sort
    assert_equal [ @readers[1].id, @readers[2].id ].sort, Announcement.audience_users(places: [ "HT" ]).ids.sort
    assert_equal 3, Announcement.audience_users(places: [ "US|MS", "HT" ]).count, "someone in both places counts once"
    assert_empty Announcement.audience_users(places: [ "US|LA" ]).ids
    assert_equal [ @readers[1].id, @readers[2].id ].sort, Announcement.audience_users(campaign_id: campaign.id).ids.sort
    assert_equal [ @readers[1].id ], Announcement.audience_users(places: [ "US|MS" ], campaign_id: campaign.id).ids

    ms.update_columns(archived_at: Time.current)
    assert_empty Announcement.audience_users(places: [ "US|MS" ]).ids, "archived facilities don't count"
    ms.update_columns(archived_at: nil)

    options = Announcement.place_options
    assert_equal({ key: "US", label: "United States", count: 2, state: false }, options.find { |o| o[:key] == "US" })
    assert_equal({ key: "US|MS", label: "Mississippi", count: 2, state: true }, options.find { |o| o[:key] == "US|MS" })
    assert_equal 2, options.find { |o| o[:key] == "HT" }[:count]
    assert_equal [ [ campaign, 2 ] ], Announcement.campaign_options
    assert_equal [ "Mississippi, United States", "Haiti" ], Announcement.place_labels([ "US|MS", "HT" ])

    sign_in_admin
    get new_admin_announcement_path
    assert_select "input[type=checkbox][name='announcement[audience][places][]'][value='US|MS']"
    assert_select "select[name='announcement[audience][campaign_id]'] option", text: "Haiti Relief (2)"
    get audience_count_admin_announcements_path, params: { audience: { places: [ "US|MS" ] } }
    assert_equal({ "count" => 2 }, response.parsed_body)
    get who_admin_announcements_path, params: { audience: { places: [ "HT" ] } }
    assert_select "td", text: "reader1"
    assert_select "td", text: "reader2"
    assert_select "td", text: "reader0", count: 0

    post admin_announcements_path, params: { announcement: { subject: "Haiti", body_html: "<p>Hi</p>", audience: { places: [ "", "HT" ], campaign_id: campaign.id } } }
    a = Announcement.last
    assert_equal({ "role" => "all", "places" => [ "HT" ], "campaign_id" => campaign.id }, a.audience)
    get admin_announcement_path(a)
    assert_select "p", text: /Haiti Relief/
    get who_admin_announcements_path(id: a.id)
    assert_select "tbody tr", 2
  end

  test "an email in any language gets the English footer and one-click unsubscribe headers" do
    a = announcement(subject: "Actualización 洪水 تحديث", body_html: "<p>Hola, 你好, مرحبا</p>")
    mail = AnnouncementMailer.with(announcement: a, user: @readers[0]).announcement
    assert_equal "Actualización 洪水 تحديث", mail.subject
    assert_equal [ "reader0@example.com" ], mail.to
    assert_equal "List-Unsubscribe=One-Click", mail["List-Unsubscribe-Post"].value
    token = @readers[0].generate_token_for(:email_preferences)
    assert_includes mail["List-Unsubscribe"].value, "/email/unsubscribe/#{token}?kind=announcements"
    html = mail.html_part.body.decoded
    assert_includes html, "你好"
    assert_includes html, "Email preferences or unsubscribe"
    assert_includes html, "/email/preferences/#{token}"
    assert_includes mail.text_part.body.decoded, "Hola, 你好, مرحبا"
  end

  test "admins write, test and send an announcement; it goes out within the daily limit" do
    sign_in_admin
    get admin_announcements_path
    assert_response :success
    get new_admin_announcement_path
    assert_select "lexxy-editor[name='announcement[body_html]']"
    get audience_count_admin_announcements_path, params: { audience: { role: "admins" } }
    assert_equal({ "count" => 1 }, response.parsed_body)

    post admin_announcements_path, params: { announcement: { subject: "Flood update", body_html: "<p>Hello</p>", audience: { role: "all" } } }
    a = Announcement.last
    assert_redirected_to admin_announcement_path(a)
    follow_redirect!
    assert_select "strong", "4"

    get preview_admin_announcement_path(a)
    assert_includes response.body, "Email preferences or unsubscribe"

    post send_test_admin_announcement_path(a)
    assert_equal [ "bob@example.com" ], ActionMailer::Base.deliveries.last.to
    assert_equal "[Test] Flood update", ActionMailer::Base.deliveries.last.subject
    assert_equal "draft", a.reload.status

    SiteSetting.instance.update!(email_daily_limit: 2)
    post deliver_admin_announcement_path(a)
    assert_equal "sending", a.reload.status
    assert_equal 4, a.recipients.count
    ActionMailer::Base.deliveries.clear
    # Turning email off after sending started still counts: that person is skipped.
    @readers[2].update_email_preferences(all_off: true)

    assert_equal 2, AnnouncementSenderJob.perform_now
    assert_equal 2, ActionMailer::Base.deliveries.size
    assert_equal 0, AnnouncementSenderJob.perform_now, "today's limit is used up"
    assert_equal "sending", a.reload.status

    travel 1.day do
      assert_equal 1, AnnouncementSenderJob.perform_now
      assert_equal({ "sent" => 3, "skipped" => 1 }, a.counts)
      assert_equal "sent", a.reload.status
    end
    assert_equal ActionMailer::Base.deliveries.map(&:to).flatten.uniq.size, ActionMailer::Base.deliveries.size, "nobody gets it twice"

    get admin_announcement_path(a)
    assert_select "li", text: "3 sent"
    get edit_admin_announcement_path(a)
    assert_redirected_to admin_announcement_path(a)
  end

  test "stopping a send leaves the rest unsent, and mail server trouble pauses instead of failing everyone" do
    a = announcement
    a.start_sending!(by: @admin)
    failing = Class.new { def initialize(*) = nil; def deliver!(*) = raise(Errno::ECONNREFUSED) }
    ActionMailer::Base.add_delivery_method :failing, failing
    AnnouncementMailer.delivery_method = :failing
    begin
      assert_equal 0, AnnouncementSenderJob.perform_now
    ensure
      AnnouncementMailer.delivery_method = :test
    end
    assert_equal 4, a.recipients.pending.count
    assert_equal 1, a.recipients.where(attempts: 1).count

    a.cancel!
    assert_equal "canceled", a.reload.status
    assert_equal({ "canceled" => 4 }, a.counts)
    assert_equal 0, AnnouncementSenderJob.perform_now
  end

  test "announcements come from the contact address with the site's name" do
    mail = AnnouncementMailer.with(announcement: announcement, user: @readers[0]).announcement
    assert_equal [ UserSystem::CONFIG[:admin_email] ], mail.from
    assert_includes mail[:from].value, SiteSetting.current.site_name
  end

  test "an announcement can be scheduled, changed or unscheduled, and goes out when due" do
    sign_in_admin
    a = announcement
    post schedule_admin_announcement_path(a), params: { scheduled_at: "2020-01-01T09:00" }
    assert_equal "draft", a.reload.status, "a time in the past is refused"

    at = 2.days.from_now.in_time_zone(Announcement.zone).change(sec: 0)
    post schedule_admin_announcement_path(a), params: { scheduled_at: at.strftime("%Y-%m-%dT%H:%M") }
    assert_equal "scheduled", a.reload.status
    assert_equal at, a.scheduled_at
    follow_redirect!
    assert_select ".announcement-scheduled"

    post unschedule_admin_announcement_path(a)
    assert_equal [ "draft", nil ], [ a.reload.status, a.scheduled_at ]

    post schedule_admin_announcement_path(a), params: { scheduled_at: at.strftime("%Y-%m-%dT%H:%M") }
    assert_equal 0, AnnouncementSenderJob.perform_now, "not due yet"
    assert_equal 0, a.recipients.count
    travel_to at + 1.minute do
      assert_equal 4, AnnouncementSenderJob.perform_now
      assert_equal "sent", a.reload.status
      assert_equal @admin, a.sent_by
    end
  end

  test "a double click on Send now, Schedule or Send test acts once" do
    sign_in_admin
    a = announcement
    post deliver_admin_announcement_path(a)
    post deliver_admin_announcement_path(a)
    assert_redirected_to admin_announcement_path(a)
    assert_equal 4, a.recipients.count, "each person is listed once"
    assert_raises(Announcement::NotEditable) { a.reload.start_sending!(by: @admin) }
    post schedule_admin_announcement_path(a), params: { scheduled_at: 2.days.from_now.strftime("%Y-%m-%dT%H:%M") }
    assert_equal "sending", a.reload.status, "scheduling after sending started does nothing"
    AnnouncementSenderJob.perform_now
    AnnouncementSenderJob.perform_now
    assert_equal 4, ActionMailer::Base.deliveries.size
    assert_equal 4, ActionMailer::Base.deliveries.map(&:to).flatten.uniq.size

    b = announcement(subject: "Second")
    at = 3.days.from_now.strftime("%Y-%m-%dT%H:%M")
    2.times { post schedule_admin_announcement_path(b), params: { scheduled_at: at } }
    assert_equal "scheduled", b.reload.status
    travel 4.days do
      AnnouncementSenderJob.perform_now
      AnnouncementSenderJob.perform_now
    end
    assert_equal 4, b.recipients.count
    assert_equal({ "sent" => 4 }, b.counts)

    ActionMailer::Base.deliveries.clear
    cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    begin
      2.times { post send_test_admin_announcement_path(b) }
    ensure
      Rails.cache = cache
    end
    assert_equal 1, ActionMailer::Base.deliveries.size
  end

  test "only admins open announcements" do
    @admin.update_columns(priv_admin: false, priv_write: true)
    sign_in_admin
    get admin_announcements_path
    assert_response :forbidden
    post admin_announcements_path, params: { announcement: { subject: "x", body_html: "<p>x</p>" } }
    assert_response :forbidden
    assert_equal 0, Announcement.count
  end
end
