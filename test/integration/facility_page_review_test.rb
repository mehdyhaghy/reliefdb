require "test_helper"

# Facility page review: 403 page for signed-in users, blank campaign choice, phone order markup.
class FacilityPageReviewTest < ActionDispatch::IntegrationTest
  setup do
    @owned = shelters(:first_shelter)
    @other = shelters(:another_shelter)
    @user = users(:bob)
  end

  def sign_in_as_member
    @user.update!(priv_admin: false, priv_write: false, priv_new_shelters: false)
    @user.shelters = [ @owned ]
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "a member who can't edit a facility gets a 403 page with a way back and a way to suggest a change" do
    sign_in_as_member
    name = @other.name
    get edit_shelter_path(@other)
    assert_response :forbidden
    assert_select "h1", text: "You can't edit this facility"
    assert_select "form[action$='/user/login']", count: 0
    assert_select ".error-actions a[href=?]", shelter_path(@other), text: "Back to facility"
    assert_select ".error-actions a", text: "Suggest a change" do |links|
      href = links.first["href"]
      assert_match %r{\A/about/contact\?message=.*#feedback\z}, href
      assert_includes CGI.unescape(href), name
    end
    assert_nil flash[:message]

    patch shelter_path(@other), params: { shelter: { name: "Hijacked" } }
    assert_response :forbidden
    assert_equal name, @other.reload.name

    get quickedit_shelters_path(id: @other.id)
    assert_response :forbidden
  end

  test "people who can't edit a facility get a Suggest a change link; its managers don't" do
    get shelter_path(@other)
    assert_select ".facility-suggest a:not(.btn)", text: "Suggest a change" do |links|
      href = CGI.unescape(links.first["href"])
      assert href.start_with?("/about/contact?message=")
      assert href.end_with?("#feedback")
      assert_includes href, @other.name
      assert_includes href, shelter_url(@other)
    end
    get css_select(".facility-suggest a").first["href"]
    assert_response :success
    assert_select "textarea[name='feedback[details]']", text: /#{Regexp.escape(@other.name)}/

    sign_in_as_member
    get shelter_path(@other)
    assert_select ".facility-suggest a", text: "Suggest a change"
    get shelter_path(@owned)
    assert_select ".facility-suggest", count: 0
    assert_select ".facility-actions a", text: /Edit facility/
  end

  test "the Contact page takes the suggested change as the feedback text" do
    get contact_about_index_path(message: "Change for Food Bank, http://example.com/shelters/1:")
    assert_response :success
    assert_select "textarea[name='feedback[details]']", text: /Change for Food Bank/
  end

  test "JSON and XHR requests from members get a plain 403" do
    sign_in_as_member
    get edit_shelter_path(@other), as: :json
    assert_response :forbidden
    assert_empty response.body
    get edit_shelter_path(@other), xhr: true
    assert_response :forbidden
    assert_empty response.body
  end

  test "signed-out visitors are still sent to log in" do
    get edit_shelter_path(@other)
    assert_redirected_to login_user_index_path
    patch shelter_path(@other), params: { shelter: { name: "Hijacked" } }
    assert_redirected_to login_user_index_path
    assert_not_equal "Hijacked", @other.reload.name
  end

  test "members who can't manage a facility can't join it to a campaign" do
    campaign = Campaign.create!(name: "2026 Spring Floods", status: "active")
    sign_in_as_member
    assert_no_difference("CampaignMembership.count") do
      post shelter_campaign_memberships_path(@other), params: { campaign_id: campaign.id }
    end
    assert_response :forbidden
  end

  test "join a campaign starts blank and a blank choice adds nothing" do
    Campaign.create!(name: "2026 Spring Floods", status: "active")
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get shelter_path(@owned)
    assert_select "select#campaign_id[required]" do
      assert_select "option:first-child[value='']", text: "Choose a campaign…"
      assert_select "option[selected]", count: 0
    end

    assert_no_difference("CampaignMembership.count") do
      post shelter_campaign_memberships_path(@owned), params: { campaign_id: "" }
    end
    assert_redirected_to shelter_path(@owned, anchor: "campaigns-heading")
    assert_equal "Choose a campaign first.", flash[:alert]
    assert_no_difference("CampaignMembership.count") do
      post shelter_campaign_memberships_path(@owned)
    end
  end

  test "needed and available come before the manager's tools and the details in the markup" do
    @owned.update!(notes: "Long notes. " * 200)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get shelter_path(@owned)
    html = response.body
    order = %w[need-heading surplus-heading manage-heading notes-heading location-heading contact-heading record-heading].map { |id| html.index(%(id="#{id}")) }
    assert order.all?, "every section is on the page"
    assert_equal order.sort, order
    assert_select "section[data-controller=fold] #facility-notes[data-fold-target=content]"
    assert_select "button.fold-more[hidden][aria-controls=facility-notes]", text: "Show more"
  end
end
