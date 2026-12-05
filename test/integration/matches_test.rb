require "test_helper"

class MatchesTest < ActionDispatch::IntegrationTest
  setup do
    @giver, @taker = Shelter.order(:id).first(2)
    @giver.update_columns(latitude: 30.31, longitude: -89.33)
    @taker.update_columns(latitude: 30.40, longitude: -89.10)
    Surplus.create!(shelter: @giver, item_id: 1, surplus_individual: 5)
    Need.create!(shelter: @taker, item_id: 1, urgency: 1, qty_needed: 3)
  end

  test "availability matches list nearby needs with distance" do
    get "/shelters/#{@giver.id}"
    match_link = css_select("a").find { |a| a.text.include?("Who needs what this facility has available") }
    assert match_link, "facility page links to availability matches"
    get match_link["href"]
    assert_response :success
    assert_select "table.matches-table tbody tr", minimum: 1
    assert_select "td", text: @taker.name
    assert_select "td", text: /\A\d+ mi\z/
  end

  test "need matches work for a facility without coordinates" do
    @taker.update_columns(latitude: nil, longitude: nil)
    get "/shelters/#{@taker.id}"
    match_link = css_select("a").find { |a| a.text.include?("Who has what this facility needs") }
    get match_link["href"]
    assert_response :success
    assert_select "td", text: @giver.name
  end
end
