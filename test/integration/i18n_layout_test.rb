require "test_helper"

# Interface language for the layout, home map and facility list: Spanish on request,
# English unchanged otherwise.
class I18nLayoutTest < ActionDispatch::IntegrationTest
  test "home page in Spanish" do
    get "/es"
    assert_response :success
    assert_select "html[lang=es-419]"
    assert_select "a.main-nav-link", "Inicio"
    assert_select "a.main-nav-link", "Centros/Organizaciones"
    assert_select ".guest-account-links a", "Iniciar sesión"
    assert_select ".guest-account-links a", "Registrarse"
    assert_select "footer.site-footer", /Conectando comunidades con apoyo local\./
    assert_select "h1", "Mapa de centros"
    assert_select "label[for=map-q]", "Buscar"
    assert_select "title", /Mapa de centros de ayuda ante desastres/
    ui_strings = JSON.parse(css_select("#ui-strings").first.text)
    assert_equal "Cargando centros…", ui_strings.dig("facility_map", "loading")
  end

  test "facility list in Spanish" do
    get "/es/facilities/list"
    assert_response :success
    assert_select "label[for=facility-q]", "Encuentre organizaciones locales, refugios y personas que pueden ayudar."
    assert_select "input#facility-q[placeholder=?]", "Nombre, organización, ciudad o país"
    assert_select "table.server-results caption", "Centros y organizaciones"
    assert_select "nav.results-navigation a, nav.results-navigation span", minimum: 1
  end

  test "links on a Spanish page stay Spanish" do
    get "/es/facilities/list"
    assert_select "a.main-nav-link", "Campañas"
    assert_select "a.main-nav-link[href='/es/campaigns']"
  end

  test "each language has its own address, linked both ways for search engines (hreflang)" do
    get "/es/about"
    assert_select "html[lang=es-419]"
    assert_select "link[rel=canonical][href$='/es/about']"
    assert_select "link[rel=alternate][hreflang=en][href$='/about']:not([href*='/es'])"
    assert_select "link[rel=alternate][hreflang=es-419][href$='/es/about']"
    assert_select "link[rel=alternate][hreflang=x-default]:not([href*='/es'])"
    assert_select ".language-picker a[hreflang=en][href='/about']"
    get "/about"
    assert_select "html[lang=en]"
    assert_select ".language-picker a[hreflang=es-419][href='/es/about']"
  end

  test "there is no ?locale= switch; the address alone decides" do
    get "/about", params: { locale: "es" }
    assert_response :success
    assert_select "html[lang=en]" # search engines send no cookie or language and see English here
  end

  test "a browser set to Spanish is sent to the Spanish address on the first visit only" do
    spanish = { "Accept-Language" => "es-MX,es;q=0.9,en;q=0.8" }
    get "/about", params: { x: "1" }, headers: spanish
    assert_redirected_to "/es/about?x=1"
    get "/about", headers: spanish # English from the picker
    assert_response :success
    assert_select "html[lang=en]"
    reset!
    get "/about", headers: { "Accept-Language" => "en-US,en;q=0.9,es;q=0.5" }
    assert_response :success
  end

  test "an address without a Spanish version doesn't loop for a Spanish browser" do
    get "/no-such-page", headers: { "Accept-Language" => "es" }
    assert_response :not_found
  end

  test "the sitemaps list every public page in both languages, with real change dates" do
    shelter = shelters(:first_shelter)
    hidden = Shelter.create!(name: "A household", facility_type: 13, status: 1, country: "US", state: "TX", town: "Austin")
    closed = Shelter.create!(name: "Gone", facility_type: 1, status: Shelter::CLOSED, country: "US", state: "TX", town: "Austin")
    campaign = Campaign.create!(name: "Test Flood", status: "active")
    Campaign.create!(name: "Secret", status: "active", editors_only: true)

    get "/sitemap.xml"
    assert_includes response.body, "/sitemaps/campaigns.xml"
    assert_match %r{/sitemaps/facilities-1\.xml</loc>\s*<lastmod>}, response.body

    get "/sitemaps/pages.xml"
    assert_includes response.body, "/es/about</loc>"
    assert_includes response.body, 'hreflang="es-419"'
    assert_includes response.body, "/fr/about</loc>"
    assert_includes response.body, 'hreflang="fr"'
    assert_includes response.body, "/pt-br/about</loc>"
    assert_includes response.body, 'hreflang="pt-BR"'
    assert_includes response.body, 'hreflang="x-default"'
    assert_not_includes response.body, "<lastmod>", "no made-up dates for the main pages"

    get "/sitemaps/facilities-1.xml"
    assert_match %r{<loc>http://www\.example\.com/shelters/#{shelter.id}</loc>\s*<lastmod>}, response.body
    assert_includes response.body, "<loc>http://www.example.com/es/shelters/#{shelter.id}</loc>"
    assert_includes response.body, "<loc>http://www.example.com/fr/shelters/#{shelter.id}</loc>"
    assert_includes response.body, "<loc>http://www.example.com/pt-br/shelters/#{shelter.id}</loc>"
    assert_not_includes response.body, "/shelters/#{hidden.id}<"
    assert_not_includes response.body, "/shelters/#{closed.id}<"

    get "/sitemaps/campaigns.xml"
    assert_includes response.body, "/es/campaigns/#{campaign.slug}</loc>"
    assert_not_includes response.body, "secret"

    get "/sitemaps/facilities-9.xml"
    assert_response :not_found
  end

  test "French has its own address, linked from the other languages" do
    get "/fr/about"
    assert_response :success
    assert_select "html[lang=fr]"
    assert_select "link[rel=canonical][href$='/fr/about']"
    assert_select "link[rel=alternate][hreflang=fr][href$='/fr/about']"
    assert_select "link[rel=alternate][hreflang=es-419][href$='/es/about']"
    assert_select ".language-picker span[aria-current]", "Français"
    assert_select ".language-picker a[hreflang=es-419][href='/es/about']"
    assert_select "a.main-nav-link[href='/fr/campaigns']"
    get "/es/about"
    assert_select ".language-picker a[hreflang=fr][href='/fr/about']"
  end

  test "a browser set to French is sent to the French address on the first visit" do
    get "/about", headers: { "Accept-Language" => "fr-CA,fr;q=0.9,en;q=0.8" }
    assert_redirected_to "/fr/about"
  end

  test "Brazilian Portuguese has its own address, tagged pt-BR" do
    get "/pt-br/about"
    assert_response :success
    assert_select "html[lang=pt-BR]"
    assert_select "link[rel=canonical][href$='/pt-br/about']"
    assert_select "link[rel=alternate][hreflang=pt-BR][href$='/pt-br/about']"
    assert_select ".language-picker span[aria-current]", "Português"
    assert_select ".language-picker a[hreflang=fr][href='/fr/about']"
    assert_select "a.main-nav-link[href='/pt-br/campaigns']"
  end

  test "a browser set to any Portuguese is sent to the Brazilian Portuguese address on the first visit" do
    get "/about", headers: { "Accept-Language" => "pt-PT,pt;q=0.9,en;q=0.8" }
    assert_redirected_to "/pt-br/about"
  end

  test "English is unchanged without a language choice" do
    get "/"
    assert_select "html[lang=en]"
    assert_select "a.main-nav-link", "Home"
    assert_select "a.main-nav-link", "Facilities/Organizations"
    assert_select ".guest-account-links a", "Log in"
    assert_select "footer.site-footer", /Connecting communities with local support\./
    assert_select "h1.visually-hidden", "Facility map"
    assert_select "title", /Disaster Relief Facility Map/

    get "/facilities/list"
    assert_select "label[for=facility-q]", "Find local organizations, shelters, and the people who can help."
    assert_select "input#facility-q[placeholder=?]", "Name, organization, city or country"
    assert_select "nav.results-navigation", /results/
  end
end
