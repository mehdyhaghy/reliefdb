require "test_helper"

class SiteSettingsTest < ActionDispatch::IntegrationTest
  setup do
    @reader = User.new(login: "settingsreader", firstname: "Pat", lastname: "Reader", email: "settings-reader@example.test",
                       verified: 1, deleted: 0, priv_read: true, priv_write: true, priv_admin: false)
    @reader.change_password("reader-password-123")
    @reader.save!(validate: false)
  end

  def sign_in(login, password)
    post login_user_index_path, params: { user: { login: login, password: password } }
  end

  test "anonymous visitors and non-admins cannot change settings" do
    get edit_admin_settings_path
    assert_redirected_to controller: "/user", action: "login"
    patch admin_settings_path, params: { site_setting: { site_name: "Hacked" } }
    assert_nil SiteSetting.first

    sign_in("settingsreader", "reader-password-123")
    get edit_admin_settings_path
    assert_response :forbidden
    patch admin_settings_path, params: { site_setting: { site_name: "Hacked" } }
    assert_nil SiteSetting.first
  end

  test "the header brand line follows the interface language" do
    get "/"
    assert_select ".brand-subtitle", "Community coordination"
    get "/es"
    assert_select ".brand-subtitle", "Coordinación comunitaria"

    @reader.update_columns(priv_admin: true)
    sign_in("settingsreader", "reader-password-123")
    patch admin_settings_path, params: { site_setting: { site_tagline_es: "Ayuda entre vecinos" } }
    get "/es"
    assert_select ".brand-subtitle", "Ayuda entre vecinos"
    get "/"
    assert_select ".brand-subtitle", "Community coordination"
  end

  test "default output matches the former hard-coded pages" do
    get "/about/contact"
    # Addresses are revealed by a click, so bots don't find them in the page (bug bash 261016-09).
    assert_select "[data-controller=email-reveal][data-email-reveal-address-value=?]", "info@reliefdatabase.org".reverse
    assert_select "a[href^='mailto:']", count: 0
    # No personal names or phone numbers by default.
    assert_select "main a[href^='tel:']", count: 0
    # The team signs the About page, in each language (bug bash 270102-005).
    { "" => "The Database Coordination Team", "/es" => "El equipo de coordinación", "/fr" => "L’équipe de coordination", "/pt-br" => "A equipe de coordenação" }.each do |prefix, team|
      get "#{prefix}/about"
      assert_select "main .signature", text: /#{team}/
      assert_select "main a[href^='tel:']", count: 0
    end
    get "/about/donate"
    assert_select "p", text: /Please write your check to:\s+Agaric/
    assert_select "address", text: /PO Box 2525/
    get root_path
    assert_select ".site-brand", text: /Relief/
    assert_select "a.quick-find-link", text: "Meals"
    # Medical lists Medical Facilities, the gold map type (bug bash 261016-029).
    medical = css_select("a.quick-find-link").find { |link| link.text == "Medical" }
    assert_match %r{\A/facilities/list\?}, medical["href"]
    assert_equal({ "types" => { "Medical Facility" => "1" }, "types_submitted" => "1" }, Rack::Utils.parse_nested_query(URI(medical["href"]).query))
    assert_select "title", text: /\| Relief Database\z/
    assert_select ".announcement", count: 0
  end

  test "admins edit contact, donate, branding and quick links" do
    sign_in("bob", "atest")
    get list_admin_index_path
    assert_select "a[href=?]", edit_admin_settings_path
    get edit_admin_settings_path
    assert_response :success
    patch admin_settings_path, params: { site_setting: {
      site_name: "Aid Hub", site_title: "Aid Hub Directory", contact_general_name: "Jordan Lee", contact_general_email: "help@example.org",
      contact_general_phone: "", donate_payee: "Aid Hub Inc.", donate_address: "1 Main St\nTown, ST 00000",
      donate_url: "https://example.org/give", quick_links: "Water | Water\nShelter | Housing"
    } }
    assert_redirected_to edit_admin_settings_path

    get "/about/contact"
    assert_select "[data-email-reveal-address-value=?]", "help@example.org".reverse
    assert_select "p", text: "Jordan Lee"
    assert_select "a[href^='tel:']", count: 0
    get "/about/donate"
    assert_select "p", text: /Aid Hub Inc\./
    assert_select "a[href='https://example.org/give']", text: "Donate online"
    get root_path
    assert_select ".site-brand", text: /Aid Hub/
    assert_select "a.quick-find-link", text: "Water"
    assert_select "a.quick-find-link", text: "Meals", count: 0
    assert_select "title", text: /\| Aid Hub Directory\z/
  end

  test "invalid settings are rejected with messages" do
    sign_in("bob", "atest")
    patch admin_settings_path, params: { site_setting: { site_name: "", donate_url: "javascript:alert(1)" } }
    assert_response :unprocessable_entity
    assert_select ".form-errors li", minimum: 2
    assert_nil SiteSetting.first
  end

  test "announcement shows when active, escapes text and hides when disabled or expired" do
    sign_in("bob", "atest")
    patch admin_settings_path, params: { site_setting: {
      banner_enabled: "1", banner_message: "<script>alert(1)</script> Shelters open", banner_severity: "urgent",
      banner_link_url: "https://example.org/updates", banner_link_text: "Updates"
    } }
    get "/about"
    assert_select ".announcement.announcement-urgent[role=alert] .announcement-message", text: /Shelters open/
    assert_select ".announcement a[href='https://example.org/updates']", text: "Updates"
    assert_not_includes response.body, "<script>alert(1)</script>"

    SiteSetting.first.update!(banner_ends_at: 1.minute.ago, banner_starts_at: 1.hour.ago)
    get "/about"
    assert_select ".announcement", count: 0

    SiteSetting.first.update!(banner_ends_at: nil, banner_starts_at: nil, banner_enabled: false)
    get "/about"
    assert_select ".announcement", count: 0
  end

  test "admins pick website and email themes; the page and account emails use them" do
    get "/about"
    assert_select "html[data-theme=relief]"

    sign_in("bob", "atest")
    get edit_admin_settings_path
    assert_select "#section-theme input[type=radio][name='site_setting[theme]']", count: SiteTheme.keys.size
    assert_select "#section-theme input[type=radio][name='site_setting[email_theme]'][value=relief][checked]"

    patch admin_settings_path, params: { site_setting: { theme: "ocean", email_theme: "contrast" } }
    assert_redirected_to edit_admin_settings_path
    get "/about"
    assert_select "html[data-theme=ocean]"

    mail = UserNotify.forgot_password(users(:bob), "https://example.test/reset")
    html = mail.html_part.body.to_s
    assert_includes html, SiteTheme.find("contrast")["color-primary"]
    assert_includes html, "href=\"https://example.test/reset\""
    assert_includes mail.text_part.body.to_s, "https://example.test/reset"

    get email_preview_admin_settings_path(theme: "ocean")
    assert_response :success
    assert_includes response.body, SiteTheme.find("ocean")["color-primary"]
  end

  test "unknown themes are rejected and the email preview is for admins only" do
    sign_in("bob", "atest")
    patch admin_settings_path, params: { site_setting: { theme: "neon" } }
    assert_response :unprocessable_entity
    assert_nil SiteSetting.first

    get logout_user_index_path
    sign_in("settingsreader", "reader-password-123")
    get email_preview_admin_settings_path
    assert_response :forbidden
  end
end
