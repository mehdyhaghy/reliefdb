require "test_helper"

class CampaignNetworksTest < ActionDispatch::IntegrationTest
  setup do
    @open = Campaign.create!(name: "Co-ops Network", status: "active", network: true)
    @past = Campaign.create!(name: "Old Barter Network", status: "archived", network: true, description: "Coordinated by Barter Hub")
    @hidden = Campaign.create!(name: "Hidden Community", status: "active", network: true, editors_only: true)
    @convoy = Campaign.create!(name: "convoy of Hope", status: "active", network: true)
  end

  test "networks have their own page in name order, never past; editors-only ones are hidden from visitors (bug bash 261017-013)" do
    get campaigns_path
    assert_select "a.campaign-name", text: "Co-ops Network", count: 0
    get campaigns_path(type: "networks")
    assert_redirected_to networks_path
    get networks_path
    assert_response :success
    assert_select "nav.main-nav a[href=?][aria-current=page]", networks_path
    assert_equal [ "convoy of Hope", "Co-ops Network", "Old Barter Network" ], css_select(".network-list .campaign-name").map(&:text)
    assert_select ".campaign-status", text: "Past", count: 0
    get campaign_path(@hidden)
    assert_response :not_found
    get "/facilities/list", params: { campaign: @hidden.slug }
    assert_select "option", text: "Hidden Community", count: 0

    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get networks_path
    assert_select "a", text: "Hidden Community"
    assert_select ".campaign-editors-only"
    get campaign_path(@hidden)
    assert_response :success
  end

  test "networks can be searched by name or by the organization coordinating them (bug bash 261017-017)" do
    get networks_path, params: { q: "barter hub" }
    assert_equal [ "Old Barter Network" ], css_select(".network-list .campaign-name").map(&:text)
    get networks_path, params: { q: "nothing like it" }
    assert_select ".muted", text: /No network matches/
  end

  test "a network page names the network and is not marked past (bug bash 261017-015)" do
    @convoy.memberships.create!(shelter: shelters(:first_shelter))
    get campaign_path(@convoy)
    assert_select ".facility-updated", text: /1 facility taking part in the convoy of Hope Network/
    assert_select "nav.breadcrumb a[href=?]", networks_path
    get campaign_path(@past)
    assert_select ".facility-updated", text: /0 facilities taking part in the Old Barter Network\./
    assert_select ".campaign-status", text: "Network"
  end

  test "a facility can join current campaigns and any network, past ones too (bug bash 261017-009)" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    shelter = shelters(:first_shelter)
    get shelter_path(shelter)
    assert_select "#campaign_id optgroup[label=Networks] option", text: "Co-ops Network"
    assert_select "#campaign_id optgroup[label=Networks] option", text: "Old Barter Network"
    assert_select "#campaign_id optgroup[label='Past networks']", count: 0
    post shelter_campaign_memberships_path(shelter), params: { campaign_id: @past.id }
    assert_includes @past.reload.facilities, shelter
  end

  test "searching add many items for a network says where it went" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get "/conditions/new", params: { type: "Surplus", shelter: shelters(:first_shelter).id, multiple: 1 }
    assert_select "fieldset[data-controller~=checklist-filter][data-checklist-filter-networks-value*=?]", "Co-ops Network"
    assert_select ".network-hint[hidden]"
  end

  test "networks are always on-going (bug bash 261018-004)" do
    assert_equal %w[ongoing], Campaign.networks.distinct.pluck(:status)
    @open.update!(status: "archived")
    assert_equal "ongoing", @open.reload.status
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get edit_admin_campaign_path(@open)
    assert_select "select#campaign_status[disabled]"
    assert_select ".field-help", "Networks are always on-going."
  end

  test "merging two networks keeps one membership per facility and sends the old addresses to the merged one (bug bash 261018-006)" do
    keep = Campaign.create!(name: "UMCOR Relief Network (this org is part of the network)", status: "ongoing", network: true, started_on: Date.new(2007, 10, 7))
    gone = Campaign.create!(name: "UMCOR (United Methodist Committee on Relief)", status: "ongoing", network: true, started_on: Date.new(2007, 2, 7))
    both, only_gone = shelters(:first_shelter), shelters(:another_shelter)
    CampaignMembership.create!(campaign: keep, shelter: both, joined_at: 1.day.ago, notes: "Field team")
    CampaignMembership.create!(campaign: gone, shelter: both, joined_at: 1.year.ago, notes: "Warehouse")
    CampaignMembership.create!(campaign: gone, shelter: only_gone)

    assert_equal 1, keep.absorb!(gone, name: "UMCOR Relief Network")
    assert_not Campaign.exists?(gone.id)
    keep.reload
    assert_equal [ "UMCOR Relief Network", "umcor-relief-network", Date.new(2007, 2, 7) ], [ keep.name, keep.slug, keep.started_on ]
    assert_equal [ both.id, only_gone.id ].sort, keep.memberships.pluck(:shelter_id).sort
    merged = keep.memberships.find_by(shelter: both)
    assert_equal "Field team\n\nWarehouse", merged.notes
    assert_operator merged.joined_at, :<, 6.months.ago
    get "/campaigns/umcor-united-methodist-committee-on-relief"
    assert_redirected_to campaign_path("umcor-relief-network")
    get "/campaigns/umcor-relief-network-this-org-is-part-of-the-network"
    assert_redirected_to campaign_path("umcor-relief-network")
  end

  test "networks sort by name or by last updated, keeping the search (bug bash 261019-010)" do
    CampaignMembership.create!(campaign: @past, shelter: shelters(:first_shelter))
    get networks_path(sort: "updated")
    assert_equal "Old Barter Network", css_select(".network-list .campaign-name").first.text
    assert_select ".network-sort a.is-current", text: "Last updated"
    assert_select "input[type=hidden][name=sort][value=updated]"
    get networks_path(q: "barter")
    assert_select ".network-sort a[href=?]", networks_path(q: "barter", sort: "updated")
    assert_select ".network-sort a.is-current", text: "Name"
  end

  test "campaigns sort by their usual order or by last updated, newest first, keeping the search (bug bash 261123-002)" do
    # The usual order follows membership activity; the cards' date also counts facility edits.
    flood = Campaign.create!(name: "Flood Relief", status: "ongoing", network: false)
    food = Campaign.create!(name: "Food Sovereignty", status: "ongoing", network: false)
    edited = shelters(:first_shelter)
    quiet = Shelter.create!(name: "Quiet Pantry", town: "Austin", state: "TX", country: "US", status: 1, facility_type: 2)
    CampaignMembership.create!(campaign: flood, shelter: edited).update_columns(updated_at: 3.days.ago)
    CampaignMembership.create!(campaign: food, shelter: quiet).update_columns(updated_at: 1.day.ago)
    edited.update_columns(updated_at: Time.current)
    quiet.update_columns(updated_at: 5.days.ago)
    get campaigns_path(type: "ongoing")
    names = css_select(".campaign-name").map(&:text)
    assert_operator names.index("Food Sovereignty"), :<, names.index("Flood Relief")
    get campaigns_path(type: "ongoing", sort: "updated")
    names = css_select(".campaign-name").map(&:text)
    assert_operator names.index("Flood Relief"), :<, names.index("Food Sovereignty")
    assert_select ".network-sort a.is-current", text: "Last updated"
    assert_select "input[type=hidden][name=sort][value=updated]"
    get campaigns_path(q: "flood")
    assert_select ".network-sort a.is-current", text: "Usual order"
    assert_select ".network-sort a[href=?]", campaigns_path(q: "flood", sort: "updated")
  end

  test "a network's facility table shows the country instead of notes; a campaign keeps its notes (bug bash 261020-002)" do
    shelter = shelters(:first_shelter)
    shelter.update_columns(country: "NP")
    CampaignMembership.create!(campaign: @open, shelter:, notes: "Network note")
    get campaign_path(@open)
    assert_select "table[data-grid-key=network-facilities] th", text: "Country"
    assert_select "table th", text: "Notes", count: 0
    assert_select "td", text: "Nepal"
    disaster = Campaign.create!(name: "Flood Response", status: "active")
    CampaignMembership.create!(campaign: disaster, shelter:, notes: "Flood note")
    get campaign_path(disaster)
    assert_select "table[data-grid-key=campaign-facilities] th", text: "Notes"
    # Every campaign shows Country right after State (bug bash 261116-001).
    assert_equal %w[State Country], css_select("table th").map { |th| th.text.strip }.each_cons(2).find { |a, _| a == "State" }
    assert_select "td", text: "Nepal"
    assert_select "input#campaign-facility-search[placeholder=?]", "Name, city, state or country"
  end

  test "the Campaigns page searches campaign names and descriptions, keeping the kind (bug bash 261020-004)" do
    Campaign.create!(name: "2026 Nepal Flood", status: "active", description: "Monsoon response")
    Campaign.create!(name: "Food Sovereignty", status: "ongoing")
    get campaigns_path(q: "monsoon")
    assert_select ".campaign-grid .campaign-name", text: "2026 Nepal Flood"
    assert_select ".campaign-grid .campaign-name", text: "Food Sovereignty", count: 0
    assert_select "a.btn", text: "Clear"
    get campaigns_path(q: "food", type: "ongoing")
    assert_select "input[type=hidden][name=type][value=ongoing]"
    assert_select ".campaign-grid .campaign-name", text: "Food Sovereignty"
    get campaigns_path(q: "zzz")
    assert_select "p.muted", text: /No campaign matches/
  end
end
