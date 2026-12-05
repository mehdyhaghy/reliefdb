require "test_helper"

class TextWithLabelHelperTest < ActionView::TestCase
  include ApplicationHelper

  test "renders safe links as links, not escaped markup" do
    html = text_with_label("Website: ", link_to("example.org", "https://example.org"))
    assert_includes html, '<a href="https://example.org">example.org</a>'
    assert_not_includes html, "&lt;a"
  end

  test "escapes plain text and keeps line breaks" do
    html = text_with_label("Notes: ", "<b>x</b>\nsecond")
    assert_includes html, "&lt;b&gt;x&lt;/b&gt;<br>second"
  end

  test "omits blank and hidden values" do
    assert_equal "", text_with_label("A", "")
    assert_equal "", text_with_label("A", "(hidden)")
  end
end
