require "test_helper"

class LegacySiteLinksTest < ActiveSupport::TestCase
  ORIGIN = "https://relief.example.org"

  test "points old domains at the current site and modernizes show paths" do
    text = "See http://www.citizencommandcenter.org/items/show/5175 and citizencommandcenter.org/conditions/list?preset=167."
    assert_equal "See https://relief.example.org/items/5175 and https://relief.example.org/conditions/list?preset=167.",
                 LegacySiteLinks.rewrite(text, ORIGIN)
  end

  test "rewrites links inside HTML and leaves other sites and emails alone" do
    html = %(<a href="http://dbase.citizenactionteam.org/shelters/show/727">guide</a> <a href="https://fema.gov">FEMA</a> info@citizencommandcenter.org)
    out = LegacySiteLinks.rewrite(html, ORIGIN)
    assert_includes out, %(href="https://relief.example.org/shelters/727")
    assert_includes out, "https://fema.gov"
    assert_includes out, "info@citizencommandcenter.org"
  end
end
