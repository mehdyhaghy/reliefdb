require "test_helper"

class HistoryRecordingTest < ActiveSupport::TestCase
  setup do
    @editor = User.first
    Current.user = @editor
    @shelter = Shelter.first
  end

  teardown { Current.reset }

  def latest_for(record)
    History.where(objtype: record.class.name, objid: record.id).order(:id).last
  end

  test "records changed fields with the editor" do
    @shelter.update!(hours: "9am-5pm", town: "Gulfport")
    entry = latest_for(@shelter)
    assert_equal @editor.id, entry.updated_by_id
    assert_includes entry.update_desc, "<b>Hours:</b>"
    assert_includes entry.update_desc, "9am-5pm"
    assert_not entry.was_new
  end

  test "private contact values are never stored" do
    @shelter.update!(mgt_phone: "555-0199")
    desc = latest_for(@shelter).update_desc
    assert_includes desc, "changed"
    assert_not_includes desc, "555-0199"
  end

  test "values are escaped" do
    @shelter.update!(hours: "<script>alert(1)</script>")
    desc = latest_for(@shelter).update_desc
    assert_includes desc, "&lt;script&gt;"
    assert_not_includes desc, "<script>"
  end

  test "saves without changes record nothing" do
    assert_no_difference("History.count") { @shelter.save! }
  end

  test "creates and deletes are recorded for needs" do
    need = Need.create!(shelter: @shelter, item: Item.first, urgency: 1, qty_needed: 4)
    assert latest_for(need).was_new
    assert_difference("History.count", 1) { need.destroy! }
    assert_equal "<b>Deleted</b>", latest_for(need).update_desc
  end

  test "nothing is recorded without a known editor" do
    Current.reset
    @shelter.update_columns(updated_by_id: nil)
    assert_no_difference("History.count") { @shelter.update!(hours: "24/7") }
  end
end
