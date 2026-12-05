require "test_helper"

# "Temporary or permanent service?" starts Unknown; the Temporary the form used to choose by itself
# is set back to Unknown (bug bash 261020-003).
class TempPermDefaultTest < ActionDispatch::IntegrationTest
  def sign_in
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "a new facility is Unknown unless someone chooses" do
    sign_in
    get new_shelter_path
    assert_select "select[name='shelter[temp_perm]'] option[selected]", text: "Unknown"
    assert_select "select[name='shelter[temp_perm]'] option", text: "Don't Know", count: 0
    post shelters_path, params: { shelter: { name: "Fresh Pantry", town: "Austin", state: "TX", country: "US", facility_type: 2, status: 1, temp_perm: "" } }
    assert_nil Shelter.find_by!(name: "Fresh Pantry").temp_perm
  end

  test "the repair undoes only a Temporary the form chose, keeping the updated date" do
    user = users(:bob)
    defaulted, chosen, permanent = Array.new(3) { |i| Shelter.create!(name: "Pantry #{i}", town: "Austin", state: "TX", country: "US", temp_perm: "Temporary") }
    permanent.update_columns(temp_perm: "Permanent")
    stamp = 2.days.ago.change(usec: 0)
    defaulted.update_columns(updated_at: stamp)
    History.create!(objtype: "Shelter", objid: defaulted.id, updated_by_id: user.id, timestamp: 1.day.ago, update_desc: "<b>Created</b><br><b>Temp perm:</b> (blank) → Temporary")
    History.create!(objtype: "Shelter", objid: chosen.id, updated_by_id: user.id, timestamp: 2.days.ago, update_desc: "<b>Temp perm:</b> (blank) → Temporary")
    History.create!(objtype: "Shelter", objid: chosen.id, updated_by_id: user.id, timestamp: 1.day.ago, update_desc: "<b>Temp perm:</b> Permanent → Temporary")
    History.create!(objtype: "Shelter", objid: permanent.id, updated_by_id: user.id, timestamp: 1.day.ago, update_desc: "<b>Temp perm:</b> (blank) → Temporary")

    assert_equal [ defaulted ], TempPermRepair.new.run
    assert_equal "Temporary", defaulted.reload.temp_perm
    assert_equal [ defaulted ], TempPermRepair.new(apply: true, user:).run
    assert_nil defaulted.reload.temp_perm
    assert_equal stamp, defaulted.updated_at
    assert_equal [ "Temporary", "Permanent" ], [ chosen.reload.temp_perm, permanent.reload.temp_perm ]
    assert History.where(objid: defaulted.id).order(:id).last.update_desc.include?("Temporary → (blank)")
  end
end
