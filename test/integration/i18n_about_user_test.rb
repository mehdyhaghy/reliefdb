require "test_helper"

# Spanish interface for the about/help pages, accounts and model labels. English names
# stay the data values: filters and saved searches keep matching on them.
class I18nAboutUserTest < ActionDispatch::IntegrationTest
  test "login page in Spanish" do
    get login_user_index_path(locale: "es")
    assert_response :success
    assert_select "h1", "Le damos la bienvenida de nuevo"
    assert_select "label[for=user_password]", "Contraseña"
    assert_select "input[type=submit][value=?]", "Iniciar sesión"
    assert_select "a", "Crear una cuenta"
  end

  test "login page stays English by default" do
    get login_user_index_path
    assert_select "h1", "Welcome back"
    assert_select "input[type=submit][value=?]", "Log in"
  end

  test "failed login message in Spanish" do
    post login_user_index_path(locale: "es"), params: { user: { login: "bob", password: "wrong" } }
    assert_response :unprocessable_entity
    assert_select "[role=alert]", /No se pudo iniciar sesión/
  end

  test "help page in Spanish keeps FAQ content from the database" do
    entry = FaqEntry.first
    get "/es/about/help"
    assert_response :success
    assert_select "main h1", "Ayuda y preguntas frecuentes"
    assert_select "h2", "Cómo registrar nuevos centros"
    assert_select "details##{entry.id} > summary", text: entry.title if entry
  end

  test "help subpages and about page in Spanish" do
    { "facility" => "Cómo usar la lista de centros", "conditions" => "Cómo usar la lista de disponibilidad/necesidades",
      "search" => "Búsqueda y filtros" }.each do |id, heading|
      get "/es/about/help", params: { id: id }
      assert_select "main h1", heading
    end
    get "/es/about"
    assert_select "main h1", "Acerca de la base de datos del Citizen Action Team"
    get "/es/about/donate"
    assert_select "main h1", "Donaciones al Citizen Action Team"
  end

  test "facility type shows in Spanish while the type filter still uses the English name" do
    shelter = shelters(:first_shelter)
    get "/es/shelters/#{shelter.id}"
    assert_response :success
    assert_select ".badge-type", "Albergue"

    get "/es/facilities/list", params: { types_submitted: "1", types: { "Shelter" => "1" } }
    assert_response :success
    assert_includes response.body, shelter.name
    get "/es/facilities/list", params: { types_submitted: "1", types: { "Warehouse" => "1" } }
    assert_not_includes response.body, shelter.name
  end

  test "facility type labels and English data values" do
    I18n.with_locale(:es) do
      assert_equal "Albergue", Shelter::FacilityType.label(1)
      assert_equal "Albergue", Shelter.first.facility_type.to_s
      assert_equal "Shelter", Shelter.first.facility_type.name
      assert_equal "Shelter", Shelter::FacilityType.levels[1]
      assert_equal "Muy urgente", Need::Urgency.label(1)
      assert_equal "Ciudad", Facility.col_names[Facility.cols.index("shelters.town")]
    end
    assert_equal "Shelter", Shelter::FacilityType.label(1)
    assert_equal "City", Facility.col_names[Facility.cols.index("shelters.town")]
  end

  test "missing state error for a new US facility in Spanish" do
    shelter = Shelter.new(name: "Clínica", country: "US")
    I18n.with_locale(:es) do
      assert_not shelter.valid?
      assert_includes shelter.errors.full_messages, "Estado no puede estar en blanco"
    end
  end

  test "missing state error appears in Spanish on the new facility form" do
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    post shelters_path(locale: "es"), params: { shelter: { name: "Sin estado", country: "US" } }
    assert_select "#error_explanation li", text: "Estado no puede estar en blanco"
  end

  test "account emails follow the interface language" do
    user = users(:bob)
    mail = I18n.with_locale(:es) { UserNotify.forgot_password(user, "https://example.test/reset").message }
    assert_equal "Base de datos de ayuda: Restablezca su contraseña", mail.subject
    assert_includes mail.text_part.body.to_s, "Hola, Bob:"
    assert_includes mail.html_part.body.to_s, "Restablecer contraseña"
    english = UserNotify.forgot_password(user, "https://example.test/reset")
    assert_equal "Relief Database: Reset your password", english.subject
    assert_equal "Hello Bob,\n\nReset your password using this link (valid for 30 minutes). If you did not request this, ignore this email.\n\nhttps://example.test/reset\n\nYour login is bob.\n", english.text_part.body.to_s
  end
end
