require "test_helper"

Capybara.register_driver(:playwright) do |app|
  Capybara::Playwright::Driver.new(app,
    browser_type: :chromium, headless: true, viewport: { width: 1400, height: 1000 },
    playwright_cli_executable_path: Rails.root.join("node_modules/.bin/playwright").to_s)
end

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :playwright

  # Path helpers given a record (shelter_path(shelter)) must not take it as the optional /es locale.
  def url_helpers
    super.tap { |helpers| helpers.define_singleton_method(:url_options) { super().merge(locale: nil) } }
  end
end
