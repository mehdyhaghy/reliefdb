require "test_helper"

class UpdatedStampHelperTest < ActionView::TestCase
  include ApplicationHelper

  attr_accessor :current_user

  setup { @editor = User.new(firstname: "Dana", lastname: "Nugent", login: "dnugent") }

  test "renders a readable date only" do
    html = updated_stamp(Time.utc(2025, 1, 25, 14, 3))
    assert_includes html, ">Jan 25, 2025</time>"
    assert_includes html, 'datetime="2025-01-25"'
    assert_not_includes html, "Nugent"
  end

  test "editor name is shown to signed-in users only" do
    assert_equal "", editor_name(@editor)
    self.current_user = User.new
    assert_equal "Dana", editor_name(@editor)
    assert_not_includes editor_name(@editor), "Nugent"
    assert_equal "", editor_name(nil)
  end

  test "missing timestamps are labelled" do
    assert_includes updated_stamp(nil), "Not recorded"
  end
end
