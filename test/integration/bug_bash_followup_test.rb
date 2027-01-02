require "test_helper"

# Second round of the bug bash sheet: the tester's priorities and items 75-103.
class BugBashFollowupTest < ActionDispatch::IntegrationTest
  setup do
    @nepal = shelters(:first_shelter)
    @nepal.update_columns(country: "NP", state: nil, town: "Kathmandu")
  end

  def sign_in
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  def list_total(path, **params)
    get path, params: params
    css_select("table[data-total]").first["data-total"].to_i
  end

  test "lists find a country by its full name" do
    filter = ->(type, text) { { "shelters.country" => { filterType: "text", type: type, filter: text } }.to_json }
    assert_equal 1, list_total("/facilities/list", grid_filters: filter.("contains", "Nepal"))
    assert_equal 1, list_total("/facilities/list", grid_filters: filter.("equals", "NP"))
    assert_equal 1, list_total("/facilities/list", q: "nepal")
    assert_equal 0, list_total("/facilities/list", grid_filters: filter.("equals", "Norway"))
    assert_equal Condition.where(shelter_id: @nepal.id).count, list_total("/conditions/listall", grid_filters: filter.("equals", "nepal"))
  end

  test "View list on the map opens the matching list" do
    get "/map/list", params: { country: "NP", state: "MA,NY", town: "Boston", type: "1", q: "kitchen" }
    target = URI(response.location)
    assert_equal "/facilities/list", target.path
    query = Rack::Utils.parse_nested_query(target.query)
    filters = JSON.parse(query["grid_filters"])
    assert_equal "NP", filters.dig("shelters.country", "filter")
    assert_equal %w[MA NY], filters.dig("shelters.state", "conditions").map { |c| c["filter"] }
    assert_equal "Boston", filters.dig("shelters.town", "filter")
    assert_equal({ Shelter::FacilityType.levels[1] => "1" }, query["types"])
    assert_equal "kitchen", query["q"]

    get "/map/list", params: { state: "MA", item: "water", country: "ALL" }
    target = URI(response.location)
    assert_equal "/conditions/listall", target.path
    filters = JSON.parse(Rack::Utils.parse_nested_query(target.query)["grid_filters"])
    assert_equal "water", filters.dig("items.name as item_name", "filter")
    assert_nil filters["shelters.country"]

    campaign = Campaign.create!(name: "2026 Nepal Floods", status: "active")
    get "/map/list", params: { campaign: campaign.slug }
    assert_redirected_to "/campaigns/#{campaign.slug}"
    get "/"
    assert_select "a[data-facility-map-target=listLink][href^='/map/list']", text: /View list/
  end

  test "the home map starts on the whole world" do
    get "/"
    assert_select "#map-country option[selected][value=ALL]"
    assert_select ".facility-map[data-facility-map-country-value=ALL]"
  end

  test "availability list shows the item after the name, then Needed, Available and Last Update, then website and phone (bug bash 261204-001, 261209-001)" do
    @nepal.update_columns(website: "https://www.wck.org/nepal")
    get "/conditions/listall"
    keys = css_select("table.data-grid thead th[data-filter-key]").map { |th| th["data-filter-key"] }
    assert_equal "items.name as item_name", keys[keys.index("shelters.name as shelter_name") + 1]
    assert_equal [ "conditions.qty_needed", "conditions.surplus_individual", "conditions.updated_at", "shelters.website", "shelters.main_phone" ],
                 keys[keys.index("items.name as item_name") + 1, 5]
    assert_select "td a[href='https://www.wck.org/nepal']", text: "wck.org/nepal"
  end

  test "signing in and out keeps the page, and signed-in pages are not kept for Back" do
    get "/shelters/#{@nepal.id}"
    login_link = css_select(".guest-account-links a").first["href"]
    assert_includes login_link, "return_to=%2Fshelters%2F#{@nepal.id}"
    get login_link
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    assert_redirected_to "/shelters/#{@nepal.id}"
    follow_redirect!
    assert_includes response.headers["Cache-Control"], "no-store"
    logout = css_select("a.btn-logout").first["href"]
    get logout
    assert_redirected_to "/shelters/#{@nepal.id}"
    get "/user/logout", params: { return_to: "//evil.example/x" }
    assert_redirected_to "/user/login"
  end

  test "matches start within 50 miles, with wider choices" do
    giver, taker = Shelter.order(:id).first(2)
    giver.update_columns(latitude: 30.31, longitude: -89.33)
    taker.update_columns(latitude: 42.36, longitude: -71.06)
    Surplus.create!(shelter: giver, item_id: 1, surplus_individual: 5)
    Need.create!(shelter: taker, item_id: 1, urgency: 1, qty_needed: 3)
    get "/conditions/#{giver.id}/matches", params: { avail: 1 }
    assert_select ".match-radius strong", text: "50 mi"
    assert_select "td", text: taker.name, count: 0
    get "/conditions/#{giver.id}/matches", params: { avail: 1, radius: "all" }
    assert_select "td", text: taker.name
  end

  test "an item in a facility links to every facility with that item, and notes get live links" do
    condition = Condition.where(shelter_id: @nepal.id).first
    get "/conditions/#{condition.id}"
    assert_select "a[href='/items/#{condition.item_id}']", text: "All facilities with this item"
    @nepal.update_columns(notes: "Details at www.wck.org/nepal.")
    get "/shelters/#{@nepal.id}"
    assert_select ".long-text a[href='https://www.wck.org/nepal']", text: "www.wck.org/nepal"
  end

  test "the existing-location picker sits below the location fields, without an inline script" do
    users(:bob).update_columns(priv_write: true)
    sign_in
    get new_shelter_path
    fields = css_select("#section-location select, #section-location input, #section-location textarea").map { |f| f["name"] || f["id"] }
    assert_operator fields.index("suggested_location"), :>, fields.index("shelter[country]")
    picker = css_select("select#suggested_location").first
    assert_nil picker["onchange"]
    assert_equal "location-fill", picker["data-controller"]
  end

  test "a host in the address never turns the page's own links into links to another site" do
    [ "/about", "/facilities/list", "/conditions/listall" ].each do |path|
      get path, params: { host: "evil.example", protocol: "javascript", port: "1" }
      assert_response :success
      hrefs = css_select("a").map { |a| a["href"].to_s }
      assert_empty hrefs.grep(%r{\A(\w+:)?//evil\.example|\Ajavascript:}i), path
    end
  end

  test "admins edit Quickstart in a rich text editor; the page keeps safe formatting only" do
    users(:bob).update_columns(priv_admin: true)
    sign_in
    get "/quick/start/edit"
    assert_select "[data-controller=rich-editor] lexxy-editor[name=quick_start_edit][attachments=false]"
    assert_select "noscript textarea[name=quick_start_edit]"
    assert_select "link[href*='vendor/lexxy/lexxy-editor']"
    patch "/quick/start", params: { quick_start_edit: "<p><br></p>" }
    assert_response :unprocessable_content
    html = "<h2>Getting started</h2><p>Use <strong>Find an item</strong> and <u>underline</u>.</p><table><tr><td>Water</td></tr></table>" \
           "<script>alert(1)</script><p onclick=\"x()\">Safe</p>"
    patch "/quick/start", params: { quick_start_edit: html }
    follow_redirect!
    assert_select ".quick-start-content h2", "Getting started"
    assert_select ".quick-start-content td", "Water"
    assert_select ".quick-start-content u", "underline"
    assert_select ".quick-start-content script", count: 0
    assert_select ".quick-start-content [onclick]", count: 0
    get "/"
    assert_select "link[rel=modulepreload][href*=lexxy]", count: 0
  end

  test "facility page: items first and folded when long, about on the side, tools last, Add a facility beside the breadcrumb" do
    users(:bob).update_columns(priv_write: true)
    sign_in
    shelter = shelters(:another_shelter)
    shelter.update_columns(mission: "Feeding families")
    10.times { |i| Need.create!(shelter: shelter, item: Item.create!(name: "Need item #{i}"), urgency: 1) }
    get "/shelters/#{shelter.id}"
    main = css_select(".facility-main").first.to_html
    assert main.index("need-heading") < main.index("surplus-heading"), "needed comes first"
    assert main.index("matches-heading") < main.index("manage-heading"), "manage tools come last"
    assert_select ".facility-side #about-heading"
    assert_select "details.condition-group:not([open]) #need-heading"
    assert_select "details.condition-group[open] #surplus-heading"
    assert_select "#manage-heading", "Manage this facility's needs and availability"
    assert_select ".page-nav-row a[href='/shelters/new']", text: /Add a facility/
    assert_select ".facility-actions a[href='/shelters/new']", count: 0
  end

  test "match page shows Updated right after Location" do
    giver, taker = Shelter.order(:id).first(2)
    Surplus.create!(shelter: giver, item_id: 1, surplus_individual: 5)
    Need.create!(shelter: taker, item_id: 1, urgency: 1, qty_needed: 3)
    get "/conditions/#{giver.id}/matches", params: { avail: 1, radius: "all" }
    headers = css_select("table.matches-table th").map(&:text)
    assert_equal "Updated", headers[headers.index("Location") + 1]
  end

  test "resource book: the list as filtered, by campaign, most recent first, at most 50 pages" do
    campaign = Campaign.create!(name: "2026 Nepal Floods", status: "active")
    campaign.memberships.create!(shelter: @nepal)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get "/facilities/list", params: { campaign: campaign.slug }
    assert_equal 1, css_select("table[data-total]").first["data-total"].to_i
    assert_select "select[name=campaign] option[selected][value=?]", campaign.slug
    assert_select "a[data-grid-export][href*='list.pdf'][href*='campaign=#{campaign.slug}']", text: /Resource book/
    get "/facilities/list.pdf", params: { campaign: campaign.slug }
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert_includes response.headers["Content-Disposition"], "#{campaign.slug}-resource-book"
  end

  test "the resource guide shrinks to its page limit, keeping the first facilities of the scope" do
    80.times { |i| Shelter.create!(name: "Kitchen #{i}", country: "US", state: "TX", town: "Austin", status: 1, facility_type: 1, notes: "Hot meals daily. " * 15) }
    scope = Shelter.where("name LIKE 'Kitchen %'").order(:id)
    pdf = ResourceGuidePdf.new(scope, title: "Test", max_pages: 3).render
    assert_operator ResourceGuidePdf.page_count(pdf), :<=, 3
    full = ResourceGuidePdf.new(scope, title: "Test", max_pages: 500).render
    assert_operator ResourceGuidePdf.page_count(full), :>, 3
  end

  test "an old item search opens in availability/needs, even from a facilities link" do
    legacy = { category: "61", item: "3102", avail_need: "Both", state: "All", linesperpage: "500" }
    search = Search.create!(user_id: users(:bob).id, save_name: "Old item search", save_data: legacy)
    assert_equal %w[conditions], search.lists
    get "/facilities/list", params: { preset: search.id }
    assert_redirected_to "/conditions/list?preset=#{search.id}"
    place = Search.create!(user_id: users(:bob).id, save_name: "Old place search", save_data: { state: "GA", category: "All" })
    assert_equal %w[facilities conditions], place.lists
    sign_in
    get "/searches/list"
    assert_select "a[href*='facilities/list?preset=#{search.id}']", count: 0
    assert_select "a[href*='conditions/list?preset=#{search.id}']"
  end

  test "facilities list shows Website in the first view and keeps Org in the Columns menu" do
    @nepal.update_columns(website: "https://www.wck.org/nepal")
    get "/facilities/list"
    keys = css_select("table.data-grid thead th[data-filter-key]").map { |th| th["data-filter-key"] }
    assert_equal "shelters.website", keys[6]
    assert_select "th[data-filter-key='shelters.organization'][data-hidden=true]"
    assert_select "td a[href='https://www.wck.org/nepal']", text: "wck.org/nepal"
  end

  test "availability/needs says which item or category it shows, with a way back to everything" do
    filter = { "items.name as item_name" => { filterType: "text", type: "equals", filter: "Water" } }.to_json
    get "/conditions/list", params: { grid_filters: filter }
    assert_select ".list-filter-note", count: 1
    assert_select ".page-heading h1 + .list-filter-note strong", "Water" # right under the title (bug bash 261116-005)
    assert_select ".list-filter-note a[href=?]", "/conditions/listall?grid_filters=&q=", text: "Show all items"
    get "/conditions/listall"
    assert_select ".list-filter-note", count: 0
  end

  test "availability/needs has a place search, and the home map finds a country by name" do
    get "/conditions/listall", params: { q: "nepal" }
    assert_equal Condition.where(shelter_id: @nepal.id).count, css_select("table[data-total]").first["data-total"].to_i
    assert_select "#place-search[value=nepal]"
    assert_select "table[data-list-search=true]"
    @nepal.update_columns(latitude: 27.7, longitude: 85.3)
    get "/map/facilities", params: { q: "Nepal" }
    assert_includes response.parsed_body["ids"], @nepal.id
    Campaign.create!(name: "Food Insecurity", status: "ongoing")
    get "/campaigns"
    assert_select "h2#campaigns-ongoing", "On-going Causes"
  end

  test "saved searches: a menu link, no 150 limit, and renaming when replacing" do
    sign_in
    get "/"
    assert_select "a.nav-link[href='/searches/list']", text: "Saved searches"
    search = Search.create!(user_id: users(:bob).id, save_name: "California fires", save_data: { from: "facilities", query: {} })
    get new_search_path
    assert_select "p", text: /1000/
    post "/searches/post", params: { selected_action: "update", update_id: search.id, newname: "Nepal facilities", from: "facilities", query: "q=nepal" }
    assert_equal "Nepal facilities", search.reload.save_name
  end

  test "typo search, list counts, public email behind a click, website above notes" do
    Rails.cache.clear
    # Exact by default; close spellings only when asked for (bug bash 261019-001).
    get "/facilities/list", params: { q: "Kathmandoo" }
    assert_select ".list-filter-note", count: 0
    assert_equal 0, css_select("table[data-total]").first["data-total"].to_i
    get "/map/facilities", params: { q: "Kathmandoo" }
    assert_empty response.parsed_body["ids"]
    get "/map/facilities", params: { q: "Kathmandoo", close: "1" }
    assert_equal "kathmandu", response.parsed_body["corrected"]
    get "/facilities/list", params: { q: "Kathmandoo", close: "1" }
    assert_select "input[name=close][checked]"
    assert_select ".list-filter-note strong", text: "kathmandu"
    assert_select "p.grid-count[data-grid-count]", text: /1 facility/
    @nepal.update_columns(public_email: "info@example.org", website: "https://example.org", notes: "See the link above.")
    get "/shelters/#{@nepal.id}"
    assert_select "[data-controller=email-reveal][data-email-reveal-address-value=?]", "info@example.org".reverse
    assert_no_match "info@example.org", response.body
    assert_select "#website-heading"
    @nepal.update_columns(latitude: 27.7, longitude: 85.3, address: "")
    get "/shelters/#{@nepal.id}"
    assert_select "figure.facility-location figcaption strong", text: "Kathmandu, Nepal"
    assert_operator response.body.index("website-heading"), :<, response.body.index("notes-heading")
  end

  test "closed facilities are hidden from the public; signed-in users can show them (bug bash 261018-012)" do
    closed = Shelter.create!(name: "Shut Down Pantry", town: "Austin", state: "TX", country: "US", status: Shelter::CLOSED, facility_type: 2)
    campaign = Campaign.create!(name: "Closed Check", status: "active")
    CampaignMembership.create!(campaign:, shelter: closed)
    get "/facilities/list", params: { q: "Shut Down" }
    assert_equal 0, css_select("table[data-total]").first["data-total"].to_i
    get "/facilities/list", params: { q: "Shut Down", show_closed: "1" }
    assert_equal 0, css_select("table[data-total]").first["data-total"].to_i
    get "/shelters/#{closed.id}"
    assert_redirected_to controller: "facilities", action: "list"
    get campaign_path(campaign)
    assert_select "a", text: "Shut Down Pantry", count: 0
    get "/"
    assert_select "input[name=closed]", count: 0

    users(:bob).update_columns(priv_admin: false, priv_write: false)
    sign_in
    get "/"
    assert_select "input[name=closed]"
    get "/facilities/list", params: { q: "Shut Down" }
    assert_equal 0, css_select("table[data-total]").first["data-total"].to_i
    assert_select "a.btn", text: "Show closed"
    get "/facilities/list", params: { q: "Shut Down", show_closed: "1" }
    assert_equal 1, css_select("table[data-total]").first["data-total"].to_i
    assert_select "a.btn", text: "Hide closed"
    get "/shelters/#{closed.id}"
    assert_response :success
    get campaign_path(campaign, show_closed: "1")
    assert_select "a", text: "Shut Down Pantry"
  end

  test "Ayer, MA finds the city in that state; an item's description shows above its list" do
    ma = Shelter.create!(name: "Stone Soup", town: "Ayer", state: "MA", country: "US", status: 1, facility_type: 2, latitude: 42.56, longitude: -71.59)
    other = Shelter.create!(name: "Ayer Pantry", town: "Ayer", state: "MN", country: "US", status: 1, facility_type: 2, latitude: 45.0, longitude: -93.0)
    assert_equal 1, list_total("/facilities/list", q: "ayer, ma")
    assert_equal 2, list_total("/facilities/list", q: "ayer")
    get "/map/facilities", params: { q: "Ayer, MA" }
    assert_includes response.parsed_body["ids"], ma.id
    assert_not_includes response.parsed_body["ids"], other.id
    item = Item.create!(name: "Affiliation: Test Network", notes: "A network of groups.\n\nSee https://example.org for more.")
    get "/conditions/list", params: { grid_filters: { "items.name as item_name" => { filterType: "text", type: "equals", filter: item.name } }.to_json }
    assert_select ".item-description h2", text: /Affiliation: Test Network/
    assert_select ".item-description a[href='https://example.org']"
  end

  test "the phone list pager offers 20, 50 or 100 rows per page (bug bash 261016-034)" do
    get "/facilities/list", params: { linesperpage: 50 }
    assert_select ".mobile-pager-sizes a.mobile-pager-size", 3
    assert_select ".mobile-pager-sizes a[aria-current=true]", text: "50"
    link = css_select(".mobile-pager-sizes a").find { |a| a.text.strip == "100" }
    assert_equal "100", Rack::Utils.parse_query(URI(link["href"]).query)["linesperpage"]
    get "/conditions/list"
    assert_select ".mobile-pager-sizes a[aria-current=true]", text: "20"
  end

  test "the facilities search box finds a facility by its number (bug bash 261016-033)" do
    closed = Shelter.create!(name: "Numbered Closed Pantry", town: "Austin", state: "TX", country: "US", status: Shelter::CLOSED, facility_type: 2)
    sign_in
    get "/facilities/list", params: { q: "##{closed.id}", show_closed: "1" }
    assert_equal 1, css_select("table[data-total]").first["data-total"].to_i
    get "/facilities/list", params: { q: closed.id.to_s, show_closed: "1" }
    assert_select "td", text: "Numbered Closed Pantry"
  end

  test "facility notes fold after a few lines on every screen, with the record's last update (bug bash 261016-016)" do
    shelter = shelters(:first_shelter)
    shelter.update_columns(notes: Array.new(40) { |i| "Line #{i}" }.join("\n"), updated_at: Time.zone.local(2012, 3, 4))
    get shelter_path(shelter)
    assert_select "section.facility-notes[data-controller=fold][data-fold-media-value=all]"
    assert_select "section.facility-notes .notes-heading time[datetime=?]", "2012-03-04"
    assert_select "section.facility-notes button.fold-more", text: "Show more"
  end

  test "the Availability/Needs list keeps Org and County in the Columns menu (bug bash 261209-005, 261215-001)" do
    get "/conditions/listall"
    %w[shelters.organization shelters.parish].each { |key| assert_select "th[data-filter-key='#{key}'][data-hidden=true]", count: 1 }
    assert_select "th[data-filter-key='shelters.main_phone'][data-hidden=false]"
    get "/facilities/list"
    assert_select "th[data-filter-key='shelters.parish'][data-hidden=false]"
  end

  test "phone cards leave out Category, list dates are short and numeric, and Mission keeps its paragraphs (bug bash 261215-001, 261209-005, 261209-007)" do
    @nepal.update_columns(mission: "From the website:\n\nWe cook for people after disasters.")
    get "/conditions/listall"
    assert_select "th[data-filter-key='categories.name'][data-hidden=true]"
    assert_select "td.card-hidden[data-label=Category]"
    updated = @nepal.conditions.first&.updated_at || Condition.first.updated_at
    assert_select "td time[datetime='#{updated.to_date.iso8601}']", text: updated.to_date.strftime("%-m/%-d/%y")
    get shelter_path(@nepal)
    assert_select ".detail-list dd > span.para", 2
  end
end
