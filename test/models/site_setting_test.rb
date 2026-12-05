require "test_helper"

class SiteSettingTest < ActiveSupport::TestCase
  test "defaults reproduce the former hard-coded values" do
    settings = SiteSetting.current
    assert_equal "Disaster Relief Database", settings.site_name
    assert_equal "Relief Database", settings.site_title
    assert_equal "Agaric", settings.donate_payee
    assert_equal [ "Meals", "Meals" ], settings.quick_link_pairs.first
    # "Shelter Supplies" was dropped from the home page buttons (bug bash 261011-101).
    assert_equal 6, settings.quick_link_pairs.size
    assert_not_includes settings.quick_link_pairs.map(&:first), "Shelter Supplies"
    assert settings.readonly?
    assert_not settings.banner_active?
  end

  test "current is cached and refreshed when settings are saved" do
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    assert_equal "Disaster Relief Database", SiteSetting.current.site_name
    SiteSetting.instance.tap { |s| s.site_name = "Aid Hub" }.save!
    assert_equal "Aid Hub", SiteSetting.current.site_name
  ensure
    Rails.cache = original
  end

  test "validates urls, emails, quick links and banner window" do
    setting = SiteSetting.instance
    setting.assign_attributes(donate_url: "javascript:alert(1)", banner_link_url: "ftp://example.org", donate_email: "nope",
                              quick_links: "Meals Meals", banner_starts_at: 2.days.from_now, banner_ends_at: 1.day.from_now,
                              banner_enabled: true, banner_message: "")
    assert_not setting.valid?
    %i[donate_url banner_link_url donate_email quick_links banner_ends_at banner_message].each do |field|
      assert setting.errors.include?(field), "expected an error on #{field}"
    end
  end

  test "banner is active only when enabled with a message inside its time window" do
    setting = SiteSetting.new(SiteSetting::DEFAULTS.merge(banner_enabled: true, banner_message: "Shelters open"))
    assert setting.banner_active?
    setting.banner_starts_at = 1.hour.from_now
    assert_not setting.banner_active?
    setting.banner_starts_at = 2.hours.ago
    setting.banner_ends_at = 1.hour.ago
    assert_not setting.banner_active?
    setting.banner_ends_at = 1.hour.from_now
    assert setting.banner_active?
    setting.banner_enabled = false
    assert_not setting.banner_active?
  end
end
