require "test_helper"

class HistoryViewTest < ActionDispatch::IntegrationTest
  test "edits made through the site appear in the facility history" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    shelter = Shelter.first
    users(:bob).update_columns(priv_write: true)
    patch shelter_path(shelter), params: { shelter: { name: shelter.name, hours: "Daily 8-8" } }
    get shelter_path(shelter)
    assert_select ".history summary", text: "Change history"
    assert_select ".history-desc", text: /Daily 8-8/
  end
end
