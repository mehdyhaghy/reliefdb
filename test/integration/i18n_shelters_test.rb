require "test_helper"

class I18nSheltersTest < ActionDispatch::IntegrationTest
  setup do
    @shelter = shelters(:first_shelter)
  end

  test "facility page in Spanish translates labels but keeps the facility name" do
    get shelter_path(@shelter, locale: "es")
    assert_response :success
    assert_select "h1", text: "Test Shelter"
    assert_select "nav.breadcrumb a", text: "← Todos los centros"
    assert_select "h2#location-heading", text: "Ubicación"
    assert_select "h2#matches-heading", text: "Buscar coincidencias"
    assert_select "h2#need-heading", text: /Necesario en este centro/
    assert_no_match "Find matches", response.body
  end

  test "new facility form is translated in Spanish" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }

    get new_shelter_path(locale: "es")
    assert_response :success
    assert_select "h1", text: "Agregar un centro"
    assert_select "label[for=shelter_name]", text: /Nombre del centro\s+\(obligatorio\)/
    assert_select "label[for=shelter_town]", text: /Ciudad/
    assert_select "input[type=submit][value=?]", "Crear centro"
    # Stored option values stay in English; only the shown text is translated.
    assert_select "select[name='shelter[is_fee_required]'] option[value=Yes]", text: "Sí"
  end

  test "edit form keeps the facility name as entered in Spanish" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get edit_shelter_path(@shelter, locale: "es")
    assert_response :success
    assert_select "h1", text: "Test Shelter"
    assert_select "input[name='shelter[name]'][value=?]", "Test Shelter"
    assert_select "nav.breadcrumb a", text: "← Volver a Test Shelter"
  end

  test "English stays unchanged" do
    get shelter_path(@shelter)
    assert_select "h2#matches-heading", text: "Find matches"
    assert_select "nav.breadcrumb a", text: "← All facilities"
  end
end
