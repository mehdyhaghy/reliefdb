require "application_system_test_case"

# A second submit of an announcement's buttons (double click, Enter twice) is blocked in the page
# (data-submit-once); the server also answers repeats with the announcement's state.
class AnnouncementDoubleClickSystemTest < ApplicationSystemTestCase
  setup do
    users(:bob).update_columns(priv_admin: true, verified: 1, deleted: 0, email: "bob@example.com")
    @announcement = Announcement.create!(subject: "Flood update", body_html: "<p>Hello</p>", created_by: users(:bob))
  end

  # Submits the form twice and returns whether each submit was let through (navigation is
  # stopped afterwards so the page stays put).
  SUBMIT_TWICE_JS = <<~JS.freeze
    (selector => {
      if (!window.submitLog) {
        window.submitLog = []
        window.addEventListener("submit", event => { window.submitLog.push(!event.defaultPrevented); event.preventDefault() })
      }
      window.submitLog.length = 0
      const form = document.querySelector(selector)
      form.requestSubmit(); form.requestSubmit()
      return [ ...window.submitLog ]
    })
  JS

  test "the send, schedule and test buttons submit once" do
    visit "/user/login"
    fill_in "user_login", with: "bob"
    fill_in "user_password", with: "atest"
    find("input[type=submit]").click
    assert_no_current_path "/user/login"

    visit "/admin/announcements/#{@announcement.id}"
    %W[/admin/announcements/#{@announcement.id}/send_test /admin/announcements/#{@announcement.id}/deliver
       /admin/announcements/#{@announcement.id}/schedule].each do |action|
      selector = "form[action='#{action}']"
      assert_selector "#{selector}[data-submit-once]"
      assert_equal [ true, false ], evaluate_script("#{SUBMIT_TWICE_JS}(#{selector.to_json})"), action
    end
  end
end
