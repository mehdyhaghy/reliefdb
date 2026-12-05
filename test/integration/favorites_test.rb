require "test_helper"

# Signed-in users star facilities and networks and find them under My favorites (bug bash 261019-005).
class FavoritesTest < ActionDispatch::IntegrationTest
  setup do
    @shelter = Shelter.order(:id).first
    @network = Campaign.create!(name: "Co-ops Network", status: "active", network: true)
    @disaster = Campaign.create!(name: "Haiti Earthquake", status: "active")
  end

  def sign_in
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "visitors see no star and are sent to sign in" do
    get shelter_path(@shelter)
    assert_select ".btn-favorite", count: 0
    get favorites_path
    assert_response :redirect
    post add_favorite_path(kind: "facility", id: @shelter)
    assert_equal 0, Favorite.count
  end

  test "a user without any privileges stars a facility and a network, sees them, and removes them" do
    users(:bob).update_columns(priv_admin: false, priv_write: false, priv_new_shelters: false)
    sign_in
    get favorites_path
    assert_select "p.muted", text: /No favorites yet/
    assert_select ".user-nav a[href=?]", favorites_path

    get shelter_path(@shelter)
    assert_select ".btn-favorite:not(.is-favorite)", text: /Favorite/
    post add_favorite_path(kind: "facility", id: @shelter), headers: { "HTTP_REFERER" => shelter_path(@shelter) }
    assert_redirected_to shelter_path(@shelter)
    post add_favorite_path(kind: "facility", id: @shelter)
    assert_equal 1, Favorite.count
    get shelter_path(@shelter)
    assert_select ".btn-favorite.is-favorite", text: /In favorites/

    get campaign_path(@disaster)
    assert_select ".btn-favorite", count: 0
    get campaign_path(@network)
    assert_select ".btn-favorite"
    post add_favorite_path(kind: "network", id: @network)

    get favorites_path
    assert_select "#favorite-facilities ~ ul a[href=?]", shelter_path(@shelter)
    assert_select "#favorite-networks ~ ul a[href=?]", campaign_path(@network)

    delete remove_favorite_path(kind: "facility", id: @shelter)
    assert_not users(:bob).favorites.exists?(favoritable: @shelter)
    assert users(:bob).favorites.exists?(favoritable: @network)
  end

  test "another user's favorites stay theirs, and a deleted network leaves no favorite behind" do
    sign_in
    post add_favorite_path(kind: "network", id: @network)
    assert_equal 1, users(:bob).favorites.count
    assert_equal 0, users(:existingbob).favorites.count
    @network.destroy!
    assert_equal 0, Favorite.count
  end
end
