require "test_helper"

class ResourceGuidePdfDownloadTest < ActionDispatch::IntegrationTest
  setup do
    @campaign = Campaign.create!(name: "Flood Response 2026", status: "active")
    @shelter = Shelter.first
    @shelter.update_columns(status: 1, facility_type: 1)
    CampaignMembership.create!(campaign: @campaign, shelter: @shelter)
  end

  test "campaign page downloads its resource guide as a PDF" do
    get campaign_path(@campaign, format: :pdf)
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert response.body.start_with?("%PDF-")
  end

  test "campaign page links to the PDF download" do
    get campaign_path(@campaign)
    assert_select "a[href=?]", campaign_path(@campaign, format: :pdf), text: /Download PDF/
  end

  test "facility list no longer offers a PDF" do
    get "/facilities/list"
    assert_select "a", text: /Download PDF/, count: 0
    get "/facilities/list", params: { listtype: "print" }
    assert_equal "text/html", response.media_type
  end
end
