require "test_helper"

class IconHelperTest < ActionView::TestCase
  include ApplicationHelper

  test "renders a decorative inline svg icon" do
    html = icon("eye", class: "sort-indicator")
    assert_includes html, 'class="icon sort-indicator"'
    assert_includes html, 'aria-hidden="true"'
    assert_includes html, "<path"
  end

  test "labels meaningful icons" do
    assert_includes icon("lock", label: "Locked"), 'aria-label="Locked"'
  end

  test "rejects unknown or unsafe icon names" do
    assert_raises(ArgumentError) { icon("../secrets") }
    assert_raises(ArgumentError) { icon("does-not-exist") }
  end
end
