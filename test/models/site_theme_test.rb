require "test_helper"

class SiteThemeTest < ActiveSupport::TestCase
  test "themes come from the Tailwind theme file, the default first" do
    assert_equal "relief", SiteTheme.keys.first
    assert_includes SiteTheme.keys, "ocean"
    assert_includes SiteTheme.keys, "contrast"
  end

  test "a theme overrides the default tokens it sets and keeps the rest" do
    relief = SiteTheme.find("relief")
    ocean = SiteTheme.find("ocean")
    assert_equal "#17665b", relief["color-primary"]
    assert_not_equal relief["color-primary"], ocean["color-primary"]
    assert_equal relief["color-danger"], ocean["color-danger"]
  end

  test "var() references resolve for emails" do
    assert_equal SiteTheme.find("relief")["font-sans"], SiteTheme.find("relief")["font-heading"]
    assert_no_match(/var\(/, SiteTheme.find("ocean")["font-heading"])
  end

  test "blank or unknown keys fall back to the default theme" do
    assert_equal "relief", SiteTheme.find(nil).key
    assert_equal "relief", SiteTheme.find("neon").key
  end

  test "every token the stylesheet uses is defined by the default theme" do
    defined = SiteTheme.find("relief").tokens.keys
    used = File.read(Rails.root.join("app/assets/stylesheets/application.css")).scan(/var\((--(?:color|font|radius|shadow)-[a-z0-9-]+)\)/).flatten.uniq
    assert_empty used - defined
  end

  test "every theme has a name in each language" do
    SiteTheme.keys.each do |key|
      %i[en es fr pt-BR].each { |locale| assert I18n.exists?("themes.#{key}.name", locale), "themes.#{key}.name in #{locale}" }
    end
  end
end
