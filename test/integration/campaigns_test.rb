require "test_helper"

class CampaignsTest < ActionDispatch::IntegrationTest
  setup do
    @shelter = Shelter.first
    @campaign = Campaign.create!(name: "2025 Texas Flooding", status: "active", started_on: Date.new(2025, 7, 4), description: "Flood relief")
    @old = Campaign.create!(name: "2005 Hurricane Katrina", status: "archived")
    @campaign.memberships.create!(shelter: @shelter, notes: "Serving meals")
  end

  def sign_in(**privileges)
    users(:bob).update_columns({ priv_admin: false, priv_write: false }.merge(privileges))
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "public campaign list, page, home strip and map filter" do
    get "/campaigns"
    assert_select ".campaign-card", text: /2025 Texas Flooding/
    assert_select ".campaign-card", text: /Katrina/
    assert_no_match(/Current campaigns/, response.body)
    get "/campaigns/#{@campaign.slug}"
    assert_select "h1", "2025 Texas Flooding"
    assert_select ".condition-name", text: @shelter.name
    assert_select "a[href=?]", "/map?campaign=#{@campaign.slug}"
    get "/"
    assert_select ".recent-campaigns .campaign-name", text: "2025 Texas Flooding"
    assert_select "a.main-nav-link[href='/campaigns']"
    @shelter.update_columns(latitude: 30.1, longitude: -90.1, status: 1)
    other = Shelter.where.not(id: @shelter.id).first
    other.update_columns(latitude: 31.1, longitude: -91.1, status: 1)
    get "/map/facilities", params: { campaign: @campaign.slug }
    ids = response.parsed_body["ids"]
    assert_includes ids, @shelter.id
    assert_not_includes ids, other.id
  end

  test "cards show the updated date before the start date (bug bash 261123-001)" do
    @shelter.update_columns(status: 1)
    get "/campaigns"
    meta = css_select(".campaign-card").find { |card| card.text.include?("2025 Texas Flooding") }.css(".campaign-meta > span").map(&:text)
    assert_operator meta.index { |text| text.start_with?("Updated") }, :<, meta.index { |text| text.start_with?("Started") }
  end

  test "campaign list has disasters and ongoing causes in two columns, older ones under More, past ones last" do
    13.times { |i| Campaign.create!(name: "Campaign #{i}", status: "active", started_on: Date.new(2020, 1, 1) + i) }
    3.times { |i| Campaign.create!(name: "Old #{i}", status: "archived", started_on: Date.new(2024, 1, 1) + i) }
    cause = Campaign.create!(name: "Food Insecurity", status: "ongoing")
    Campaign.create!(name: "Housing", status: "ongoing")
    @campaign.memberships.first.update_columns(joined_at: Time.zone.local(2025, 7, 5))
    cause.memberships.create!(shelter: Shelter.second)
    get "/campaigns"
    disasters = css_select("#campaigns-disasters + .campaign-grid .campaign-name").map(&:text)
    assert_equal 12, disasters.size
    assert_equal "2025 Texas Flooding", disasters.first
    assert_equal "Campaign 12", disasters.second
    assert_select "#campaigns-disasters + .campaign-grid .campaign-status", count: 0
    more = css_select("#campaigns-disasters ~ .past-campaigns:not(.past-disasters) .campaign-name").map(&:text)
    assert_equal [ "Campaign 1", "Campaign 0" ], more
    # Older disasters come last, folded, still by first joined (start date here); never labeled Past (bug bash 261017-024, -025).
    assert_select "#campaigns-disasters ~ details.past-disasters:not([open]) #campaigns-past-disasters", text: /Older Disaster Data/
    past = css_select("details.past-disasters .campaign-name").map(&:text)
    assert_equal [ "Old 2", "Old 1", "Old 0", "2005 Hurricane Katrina" ], past
    assert_select ".campaign-status", text: "Past", count: 0
    assert_equal [ "Food Insecurity", "Housing" ], css_select("#campaigns-ongoing + .campaign-grid .campaign-name").map(&:text)
    assert_select "#campaigns-ongoing ~ .past-disasters", count: 0
    assert_select "#campaigns-ongoing ~ .campaign-grid .campaign-status", count: 0
    assert_select "a[href='/admin/campaigns/new']", count: 0
    sign_in(priv_admin: true)
    get "/campaigns"
    assert_select "a[href='/admin/campaigns/new']", text: /New campaign/
  end

  test "facility managers can join and leave campaigns; others cannot" do
    post "/shelters/#{@shelter.id}/campaign_memberships", params: { campaign_id: @campaign.id }
    assert_response :forbidden
    sign_in
    post "/shelters/#{@shelter.id}/campaign_memberships", params: { campaign_id: @campaign.id }
    assert_response :forbidden
    sign_in(priv_write: true)
    other = Shelter.where.not(id: @shelter.id).first
    post "/shelters/#{other.id}/campaign_memberships", params: { campaign_id: @campaign.id }
    assert_redirected_to shelter_path(other, anchor: "campaigns-heading")
    assert @campaign.facilities.exists?(other.id)
    membership = @campaign.memberships.find_by(shelter: other)
    delete "/shelters/#{other.id}/campaign_memberships/#{membership.id}"
    assert_not @campaign.facilities.exists?(other.id)
    post "/shelters/#{other.id}/campaign_memberships", params: { campaign_id: @old.id }
    assert_response :not_found
  end

  test "admins manage campaigns" do
    get "/admin/campaigns"
    assert_response :redirect
    sign_in(priv_admin: true)
    get "/admin/campaigns"
    assert_select "td", text: "2025 Texas Flooding"
    post "/admin/campaigns", params: { campaign: { name: "2026 Test Response", status: "active" } }
    created = Campaign.find_by!(name: "2026 Test Response")
    assert_equal "2026-test-response", created.slug
    patch "/admin/campaigns/#{created.slug}", params: { campaign: { name: "2026 Test Response", status: "archived" } }
    assert_equal "archived", created.reload.status
    post "/admin/campaigns/#{created.slug}/add_facility", params: { shelter_id: @shelter.id.to_s }
    assert created.facilities.exists?(@shelter.id)
    delete "/admin/campaigns/#{created.slug}"
    assert_not Campaign.exists?(created.id)
  end

  test "older disasters are listed after current ones, never labeled Past (bug bash 261017-024)" do
    get "/campaigns", params: { type: "disasters" }
    current = css_select(".campaign-columns .campaign-grid").first
    assert_match(/Texas Flooding/, current.text)
    assert_no_match(/Katrina/, current.text)
    assert_select "h2#campaigns-past-disasters", text: /Older Disaster Data/
    assert_select "h2#campaigns-past-disasters + .campaign-grid .campaign-card", text: /Katrina/ do
      assert_select ".campaign-status", count: 0
    end
    @campaign.update!(status: "archived")
    get "/campaigns"
    assert_select "#campaigns-disasters ~ p.muted", "No current disasters."
    assert_select "details.past-disasters[open] .campaign-name", count: 2
    get campaign_path(@old)
    assert_select ".facility-badges .campaign-status", count: 0
    get campaign_path(Campaign.create!(name: "2026 Storm", status: "active"))
    assert_select ".facility-badges .campaign-status", "Active"
  end

  test "admins reach campaigns from Administration and search, filter and sort them" do
    Campaign.create!(name: "Food Insecurity", status: "ongoing")
    Campaign.create!(name: "2024 Hurricanes Milton/Helene", status: "archived", started_on: Date.new(2024, 10, 1))
    @old.memberships.create!(shelter: Shelter.second)
    sign_in(priv_admin: true)
    get "/admin/list"
    assert_select ".admin-section a[href=?]", "/admin/campaigns", text: "Manage campaigns"
    get "/admin/campaigns"
    # Newest activity first, then by start date.
    names = css_select("table.admin-table tbody tr td:first-child a").map(&:text)
    assert_equal [ "2005 Hurricane Katrina", "2025 Texas Flooding", "2024 Hurricanes Milton/Helene", "Food Insecurity" ], names
    assert_select ".campaign-status-filter a[aria-current=true]", text: /All\s+4/
    assert_select ".campaign-status-filter a[href=?]", "/admin/campaigns?status=archived", text: /Archived\s+2/
    assert_select ".campaign-status-filter a", text: /Ongoing\s+1/
    get "/admin/campaigns", params: { status: "archived" }
    assert_equal [ "2005 Hurricane Katrina", "2024 Hurricanes Milton/Helene" ], css_select("table.admin-table tbody td:first-child a").map(&:text)
    get "/admin/campaigns", params: { q: "hurricane" }
    assert_equal 2, css_select("table.admin-table tbody tr").size
    assert_select ".campaign-status-filter a", text: /All\s+2/
    assert_select ".campaign-status-filter a", text: /Active\s+0/
    get "/admin/campaigns", params: { q: "hurricane", status: "active" }
    assert_select "p.muted", "No campaigns match."
    get "/admin/campaigns", params: { sort: "name", dir: "asc" }
    assert_equal [ "2005 Hurricane Katrina", "2024 Hurricanes Milton/Helene", "2025 Texas Flooding", "Food Insecurity" ], css_select("table.admin-table tbody td:first-child a").map(&:text)
    assert_select "th[aria-sort=ascending] a[href=?]", "/admin/campaigns?dir=desc&sort=name"
    get "/admin/campaigns", params: { sort: "facilities", dir: "asc" }
    assert_equal [ "2024 Hurricanes Milton/Helene", "Food Insecurity" ], css_select("table.admin-table tbody td:first-child a").map(&:text).first(2)
    get "/admin/campaigns", params: { sort: "bogus", dir: "sideways" }
    assert_response :success
  end

  test "campaign pages open with a map beside the title and list facilities in a grid" do
    @shelter.update_columns(latitude: 29.76, longitude: -95.37, status: 1)
    get campaign_path(@campaign)
    assert_select ".campaign-top.has-map .campaign-intro h1", "2025 Texas Flooding"
    assert_select ".campaign-top .campaign-map[data-controller=matches-map]"
    points = JSON.parse(css_select(".campaign-map").first["data-matches-map-points-value"])
    assert_equal [ 29.76, -95.37, @shelter.name.strip, shelter_path(@shelter) ], points.first.first(4)
    assert_select "table.data-grid td a.condition-name[href=?]", shelter_path(@shelter)
    assert_select "table.data-grid td", text: "Serving meals"
    @campaign.update!(status: "ongoing")
    get campaign_path(@campaign)
    assert_select ".campaign-map"
  end

  test "campaign pages have a search box and color rows by facility type with a key (bug bash 261114-001, 261114-002)" do
    type = @shelter.read_attribute(:facility_type)
    get campaign_path(@campaign)
    assert_select "input#campaign-facility-search[data-grid-quick-filter][placeholder=?]", "Name, city, state or country"
    assert_select "table.data-grid th[data-quick-filter=false]", text: "Notes"
    assert_select "table.data-grid tr.facility-type-row[style*=?]", Shelter::FacilityType.colors[type]
    assert_select ".facility-type-legend li", 1
    assert_select ".facility-type-legend li", text: Shelter::FacilityType.label(type)
    assert_select ".facility-type-legend a", 0
  end

  test "network pages search by country too (bug bash 261114-001)" do
    network = Campaign.create!(name: "Mutual Aid Network", status: "active", network: true)
    network.memberships.create!(shelter: @shelter)
    get campaign_path(network)
    assert_select "input#campaign-facility-search[placeholder=?]", "Name, city, state or country"
  end

  test "campaign headings and home buttons open one kind of campaign" do
    cause = Campaign.create!(name: "Food Insecurity", status: "ongoing")
    get "/campaigns"
    assert_select "h2 a[href=?]", "/campaigns?type=disasters"
    assert_select "h2 a[href=?]", "/campaigns?type=ongoing"
    get "/campaigns", params: { type: "disasters" }
    assert_select "h1", "Natural Disasters"
    assert_select ".campaign-card", text: /Texas Flooding/
    assert_select ".campaign-card", text: /Katrina/
    assert_select ".campaign-card", text: /#{cause.name}/, count: 0
    get "/campaigns", params: { type: "ongoing" }
    assert_select ".campaign-card", text: /#{cause.name}/
    assert_select ".campaign-card", text: /Texas Flooding/, count: 0
    get "/"
    assert_select ".recent-campaigns-links a[href=?]", "/campaigns?type=disasters"
    assert_select ".recent-campaigns-links a[href=?]", "/campaigns?type=ongoing"
  end

  test "lists open the full map from their small map, not a separate button" do
    get "/facilities/list"
    assert_select ".list-map-box a[data-grid-map][href^='/map?']", text: /Larger map/
    assert_select "a.map-thumb-btn", count: 0
    get "/conditions/list"
    assert_select ".list-map-box a[data-grid-map][href^='/map?']", text: /Larger map/
  end

  test "disaster campaign pages point to the list below; the Facilities list shows its count on the intro line" do
    get campaign_path(@campaign)
    assert_select ".facility-updated a[href='#facilities-heading']", "See list of orgs below"
    @campaign.update!(status: "ongoing")
    get campaign_path(@campaign)
    assert_select ".facility-updated a[href='#facilities-heading']", "See list of orgs below"
    get "/facilities/list"
    assert_select ".list-search-intro-row [data-grid-count-mirror]", /facilit/
    assert_select ".list-search-intro-row a[href='#list-start']", "See list below"
    assert_select "#list-start[data-grid-count]"
    assert_select "table.data-grid[data-grid-help*='Click a column name']"
    assert_select "#header .quick-find a.header-suggest[href='/about/contact#suggest']"
    get "/conditions/list"
    assert_select ".page-description", /See list of posted availabilities and needs below/
    get "/"
    assert_select ".service-note a[href='/about/contact#suggest']"
    assert_select "footer a[href='/about/contact#suggest']"
  end
end
