require "application_system_test_case"

# The list beside the map keeps the rows "Show more" added when the map moves; on a phone,
# scrolling over the map pans it (bug bash 261016-022).
class MapListSystemTest < ApplicationSystemTestCase
  setup do
    35.times do |n|
      Shelter.create!(name: "Harbor Stop #{n}", country: "US", state: "MA", town: "Boston", facility_type: 1, status: 1,
                      latitude: 42.36 + n * 0.001, longitude: -71.06 + n * 0.001)
    end
  end

  # The list redraws after each map load; under a busy full run that can take a few seconds.
  test "moving the map keeps the longer list" do
    visit "/?q=Harbor"
    assert_selector ".map-result", count: 30, wait: 10
    find(".map-result-more button").click
    assert_selector ".map-result", count: 35, wait: 10
    url = current_url
    drag_by(".map-canvas", 15, 10)
    assert_no_current_path url
    assert_selector ".map-result", count: 35, wait: 10
    # A new search starts the list over.
    fill_in "q", with: "Harbor Stop"
    find("[data-facility-map-target=query]").send_keys(:enter)
    assert_selector ".map-result", count: 30, wait: 10
  end

  private

  def drag_by(selector, dx, dy)
    page.driver.with_playwright_page do |browser_page|
      box = browser_page.locator(selector).bounding_box
      x = box["x"] + box["width"] / 2
      y = box["y"] + box["height"] / 2
      browser_page.mouse.move(x, y)
      browser_page.mouse.down
      browser_page.mouse.move(x + dx, y + dy, steps: 5)
      browser_page.mouse.up
    end
  end
end
