require "test_helper"

# Admins add many facilities to a campaign or network at once: find, tick, add (bug bash 261204-003).
class CampaignBulkAddTest < ActionDispatch::IntegrationTest
  setup do
    @network = Campaign.create!(name: "Food Co-ops", status: "active", network: true)
    @first, @second = shelters(:first_shelter), shelters(:another_shelter)
    @nairobi = Shelter.create!(name: "Nairobi Food Bank", town: "Nairobi", country: "KE")
    @network.memberships.create!(shelter: @second)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "a search lists matching facilities not in the campaign yet, and Add selected adds the ticked ones" do
    get edit_admin_campaign_path(@network, find: "test shelter")
    assert_select "#bulk-add-heading"
    assert_select "input[name='shelter_ids[]'][value=?]", @first.id.to_s
    assert_select "input[name='shelter_ids[]'][value=?]", @second.id.to_s, count: 0

    get edit_admin_campaign_path(@network, find: "africa")
    assert_select "input[name='shelter_ids[]'][value=?]", @nairobi.id.to_s

    post add_facilities_admin_campaign_path(@network), params: { shelter_ids: [ @first.id, @nairobi.id, @second.id, "x" ], find: "africa" }
    assert_redirected_to edit_admin_campaign_path(@network, find: "africa", anchor: "bulk-add-heading")
    assert_equal "Added 2 facilities.", flash[:notice]
    assert_equal [ @first, @second, @nairobi ].map(&:id).sort, @network.facilities.pluck(:id).sort

    post add_facilities_admin_campaign_path(@network), params: { shelter_ids: [ @first.id ] }
    assert_equal "No facilities added.", flash[:alert]
  end

  test "a list of facility IDs finds those facilities" do
    get edit_admin_campaign_path(@network, find: "#{@first.id}, #{@nairobi.id}")
    assert_select "input[name='shelter_ids[]']", count: 2
  end

  test "editors who are not admins keep the one-by-one form only" do
    users(:bob).update_columns(priv_admin: false, priv_write: true)
    get edit_admin_campaign_path(@network, find: "test shelter")
    assert_response :success
    assert_select "#bulk-add-heading", count: 0
    post add_facilities_admin_campaign_path(@network), params: { shelter_ids: [ @first.id ] }
    assert_response :forbidden
    assert_not @network.facilities.exists?(@first.id)
  end
end
