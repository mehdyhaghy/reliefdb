require "test_helper"

class DataQualityChecksTest < ActionDispatch::IntegrationTest
  setup do
    @gap = Shelter.first
    @gap.update_columns(name: "Gap Shelter", facility_type: 1, status: 0, address: "", town: "", state: "MS", zip: nil,
                        main_phone: "SCROLL DOWN", email: "", website: "", client_contact_phone: "", client_contact_email: "",
                        latitude: nil, longitude: nil, mgt_phone: "555-0100")
    @complete = Shelter.where.not(id: @gap.id).first
    @complete.update_columns(facility_type: 1, status: 1, address: "1 Main St", town: "Gulfport", state: "MS", zip: 39501,
                             main_phone: "228-555-0100", latitude: 30.4, longitude: -89.1, updated_at: Time.current)
    users(:bob).update_columns(priv_admin: true)
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "missing details are detected and scored" do
    missing = DataQualityReport.missing_for(@gap)
    assert_includes missing, "street address"
    assert_includes missing, "city, state or country"
    assert_includes missing, "ZIP code"
    assert_includes missing, "contact details"
    assert_includes missing, "status"
    assert_empty DataQualityReport.missing_for(@complete).reject { |label| label == "map location" }
    ids = DataQualityReport.new.check(:needs_attention).scope.map(&:id)
    assert_includes ids, @gap.id
    assert_not_includes ids, @complete.id
  end

  test "check pages list, filter and page through matches" do
    get "/admin/data_quality"
    assert_select "tr#missing_address a[href^='/admin/data_quality/missing_address']", text: "Review"
    get "/admin/data_quality/missing_address", params: { state: "ms" }
    assert_select "td a", text: "Gap Shelter"
    assert_select ".dq-missing"
    get "/admin/data_quality/missing_address", params: { state: "TX" }
    assert_select "td a", text: "Gap Shelter", count: 0
    get "/admin/data_quality/not_a_check"
    assert_response :not_found
  end

  test "CSV export has the matches but no private contact fields" do
    get "/admin/data_quality/no_contact.csv"
    assert_equal "text/csv", response.media_type
    assert response.body.start_with?("\uFEFF"), "CSV starts with a UTF-8 byte-order mark"
    rows = CSV.parse(response.body.delete_prefix("\uFEFF"), headers: true)
    row = rows.find { |r| r["id"] == @gap.id.to_s }
    assert row
    assert_includes row["missing"], "contact details"
    assert_not_includes response.body, "555-0100"
    assert_not_includes rows.headers, "mgt_phone"
  end

  test "users without write access cannot open checks; editors can (bug bash 261019-003)" do
    users(:bob).update_columns(priv_admin: false, priv_write: false)
    get "/admin/data_quality/missing_address"
    assert_response :forbidden
    users(:bob).update_columns(priv_write: true)
    get "/admin/data_quality/missing_address"
    assert_response :success
  end

  test "facility grid can show and filter by blank address" do
    get "/facilities/list", params: { hidden: "", grid_filters: { "shelters.address" => { filterType: "text", type: "blank" } }.to_json }
    assert_select "th[data-filter-key='shelters.address']"
    assert_select "td a", text: "Gap Shelter"
    get "/facilities/list"
    assert_select "th[data-filter-key='shelters.address']", count: 0
  end

  test "editors see what a facility is missing" do
    get "/shelters/#{@gap.id}"
    assert_select ".missing-info", text: /street address/
    get "/shelters/#{@complete.id}"
    assert_select ".missing-info", count: 0
  end
end
