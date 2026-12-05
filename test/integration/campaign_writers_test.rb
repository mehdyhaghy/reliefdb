require "test_helper"

# Anyone with write access creates and edits campaigns, like facilities; only admins delete them (bug bash 261023-001).
class CampaignWritersTest < ActionDispatch::IntegrationTest
  setup do
    @gaza = Campaign.create!(name: "Gaza", status: "active")
    users(:bob).update_columns(priv_admin: false, priv_write: true)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "editors see New campaign and Edit, create and edit campaigns, add facilities, but can't delete or open the admin list" do
    get campaigns_path
    assert_select ".page-actions a[href=?]", new_admin_campaign_path
    get networks_path
    assert_select ".page-actions a[href=?]", new_admin_campaign_path
    get campaign_path(@gaza)
    assert_select "a[href=?]", edit_admin_campaign_path(@gaza)

    get new_admin_campaign_path
    assert_response :success
    assert_select "nav.breadcrumb a[href=?]", campaigns_path
    post admin_campaigns_path, params: { campaign: { name: "Sudan Floods", status: "active" } }
    campaign = Campaign.find_by!(name: "Sudan Floods")
    assert_redirected_to edit_admin_campaign_path(campaign)
    follow_redirect!
    assert_select ".danger-zone", count: 0

    patch admin_campaign_path(campaign), params: { campaign: { description: "Flood relief" } }
    assert_equal "Flood relief", campaign.reload.description
    shelter = Shelter.order(:id).first
    post add_facility_admin_campaign_path(campaign), params: { shelter_id: shelter.id }
    assert_equal [ shelter ], campaign.facilities.to_a

    delete admin_campaign_path(campaign)
    assert Campaign.exists?(campaign.id)
    get admin_campaigns_path
    assert_response :forbidden
  end

  test "a name like an existing campaign asks first, and Create anyway creates it" do
    post admin_campaigns_path, params: { campaign: { name: "GAZA 2025", status: "active" } }
    assert_response :unprocessable_entity
    assert_select ".form-errors a[href=?]", campaign_path(@gaza)
    assert_not Campaign.exists?(name: "GAZA 2025")
    post admin_campaigns_path, params: { campaign: { name: "GAZA 2025", status: "active" }, create_anyway: "1" }
    assert Campaign.exists?(name: "GAZA 2025")
    assert_equal [], Campaign.similar_to("Gazania")
  end

  test "users without write access get neither the button nor the pages" do
    users(:bob).update_columns(priv_write: false)
    get campaigns_path
    assert_select ".page-actions a[href=?]", new_admin_campaign_path, count: 0
    get new_admin_campaign_path
    assert_response :forbidden
  end
end
