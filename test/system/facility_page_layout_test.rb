require "application_system_test_case"

# Phones show Needed, Available and the manager's tools before the facility's details;
# desktops show the details in the wider left column, the items on the right. Long notes fold behind "Show more" on every screen (bug bash 261016-016).
class FacilityPageLayoutTest < ApplicationSystemTestCase
  HEADINGS = %w[need-heading surplus-heading manage-heading about-heading notes-heading location-heading contact-heading record-heading].freeze

  setup do
    @shelter = shelters(:first_shelter)
    @shelter.update!(notes: Array.new(40) { |i| "Line #{i + 1} of the notes about intake, hours and parking." }.join("\n"),
                     mission: "Feeding families")
    Need.create!(shelter: @shelter, item: Item.first, qty_needed: 5, urgency: 3)
    visit login_user_index_path
    find('[name="user[login]"]').set("bob")
    find('[name="user[password]"]').set("atest")
    find('input[type="submit"]').click
    assert_current_path "/facilities/list"
  end

  # The browser is shared between tests: put the window back to the default size.
  teardown { resize(1400, 1000) }

  def resize(width, height)
    current_window.resize_to(width, height)
  end

  def boxes
    page.evaluate_script(<<~JS)
      Object.fromEntries(#{HEADINGS.to_json}.map((id) => {
        const box = document.getElementById(id).closest("section").getBoundingClientRect()
        return [id, { top: box.top + window.scrollY, left: box.left }]
      }))
    JS
  end

  test "on phones the items and the manager's tools come first, then the details" do
    resize(390, 844)
    visit shelter_path(@shelter)
    assert_selector "#need-heading"
    tops = boxes.values_at(*HEADINGS).map { |box| box["top"] }
    assert_equal tops.sort, tops, "sections in phone order: #{HEADINGS.zip(tops).inspect}"
    assert page.evaluate_script("document.documentElement.scrollWidth <= document.documentElement.clientWidth"), "no sideways scrolling"

    assert_button "Show more"
    if ENV["SCREENSHOTS"]
      save_screenshot(Rails.root.join("tmp/screenshots/facility-390-top.png").to_s)
      page.execute_script("document.getElementById('notes-heading').scrollIntoView()")
      save_screenshot(Rails.root.join("tmp/screenshots/facility-390-folded.png").to_s)
    end
    folded = page.evaluate_script("document.getElementById('facility-notes').clientHeight")
    click_button "Show more"
    assert_no_button "Show more"
    assert_operator page.evaluate_script("document.getElementById('facility-notes').clientHeight"), :>, folded
    save_screenshot(Rails.root.join("tmp/screenshots/facility-390.png").to_s) if ENV["SCREENSHOTS"]
  end

  test "on desktops the details and notes are in the wider left column, the items on the right (bug bash 261018-009)" do
    resize(1366, 900)
    visit shelter_path(@shelter)
    assert_selector "#need-heading"
    box = boxes
    assert_operator box["about-heading"]["left"], :<, box["need-heading"]["left"]
    assert_operator box["about-heading"]["top"], :<, box["notes-heading"]["top"]
    assert_operator box["notes-heading"]["left"], :<, box["manage-heading"]["left"]
    widths = page.evaluate_script("['.facility-side', '.facility-main'].map((s) => document.querySelector(s).getBoundingClientRect().width)")
    assert_operator widths[0], :>, widths[1]
    click_button "Show more"
    assert_text "Line 40 of the notes"
    save_screenshot(Rails.root.join("tmp/screenshots/facility-1366.png").to_s) if ENV["SCREENSHOTS"]
  end
end
