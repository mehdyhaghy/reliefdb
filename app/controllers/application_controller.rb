class ApplicationController < ActionController::Base
  # Add CSRF protection
  protect_from_forgery with: :exception

  # Use modern layout by default
  layout "modern"

  # Make current_user available to views
  helper_method :current_user, :can_manage_shelter?, :visitor_country, :map_start_country, :optional_cookies?, :cookie_choice_made?

  # Named crawlers share one budget per crawler, from however many addresses (CrawlerLimit).
  before_action :limit_crawler

  # Add security headers
  before_action :set_security_headers
  around_action :switch_locale

  # Legacy authentication filters
  before_action :cleanup_expired_session
  before_action :login_required
  before_action { Current.user = current_user }
  before_action :log_auth
  after_action :update_session_activity
  after_action :remember_staff_visitor
  # Pages seen while signed in can show private contacts: never keep them for the Back button.
  after_action { response.headers["Cache-Control"] = "no-store, private" if current_user && request.format.html? }

  # Block only genuinely old browsers; relief workers often use older phones and locked-down PCs.
  allow_browser versions: { safari: 15.4, chrome: 100, firefox: 100, opera: 85, ie: false },
    block: :reject_unsupported_browser

  # Legacy filter defaults for the disaster relief application
  FACILITY_DEFAULTS = {
    state: "All",
    county: "All",
    region: "All",
    show_closed: "0",
    show_only_my: "0",
    show_regional: "0",
    types: Hash[*Shelter::FacilityType.levels.values.sort.collect { |ftp|[ ftp, "1" ] }.flatten],
    linesperpage: 50
  }

  CONDITION_DEFAULTS = {
    urgency_levels: { "1" => 1, "2" => 1, "3" => 1, "4" => 1 },
    avail_need: "Both",
    fac_include: "Selected",
    category: "All",
    item: "All"
  }


  # Each crawler gets CrawlerLimit::PER_MINUTE requests a minute in all; past that it is told to
  # come back in a minute, before any other work is done for the request.
  def limit_crawler
    name = CrawlerLimit.name_for(request.user_agent)
    return unless name && CrawlerLimit.over?(name)
    response.headers["Retry-After"] = CrawlerLimit::RETRY_AFTER.to_s
    render plain: "Too many requests from #{name}. Try again in a minute.\n", status: :too_many_requests
  end

  # Accept compact multi-select inputs while retaining existing saved filter URLs.
  def normalize_filter_selections
    if params[:include_options].is_a?(Array)
      %w[show_closed show_regional show_only_my].each do |key|
        params[key] = params[:include_options].include?(key) ? "1" : "0"
      end
    end
    if params[:facility_types].is_a?(Array)
      names = params[:facility_types] & Shelter::FacilityType.levels.values
      params[:types] = names.index_with { "1" }
    end
    if params[:selected_urgencies].is_a?(Array)
      levels = params[:selected_urgencies] & Need::Urgency.levels.keys.map(&:to_s)
      params[:urgency_levels] = levels.index_with { "1" }
    end
  end

  # Closed facilities are for signed-in users only, and only when asked for ("Show closed", bug bash 261018-012).
  def show_closed?
    current_user.present? && params[:show_closed] == "1"
  end
  helper_method :show_closed?

  # Searches match the exact spelling unless "Include close spellings" is ticked (bug bash 261019-001).
  def close_spellings?(source = params) = source[:close].to_s == "1"
  helper_method :close_spellings?

  # Archived facilities and items, likewise for admins only ("Show archived"); never trashed ones.
  def show_archived?
    current_user&.priv_admin.present? && params[:show_archived] == "1"
  end
  helper_method :show_archived?

  def can_manage_shelter?(shelter_id)
    return false unless current_user
    return true if current_user.priv_admin || current_user.priv_write
    @managed_shelter_ids ||= current_user.shelters.pluck(:id)
    @managed_shelter_ids.include?(shelter_id.to_i)
  end

  # Session timeout in minutes
  SESSION_TIMEOUT = 30.minutes
  # "Keep me signed in" at login stretches it to 7 days, also across browser restarts (bug bash 261016-018).
  REMEMBER_TIMEOUT = 7.days

  def session_timeout = session[:remember] ? REMEMBER_TIMEOUT : SESSION_TIMEOUT

  # Legacy authentication methods
  def log_auth
    if current_user
      response.headers["X-Cat-Auth-User"] = current_user.login
    end
  end

  # Helper method to get current user from session
  def current_user
    return @current_user if defined?(@current_user)

    # Check if user session exists and is not expired
    if session[:user_id] && session[:last_activity] &&
       (Time.current - parse_session_time(session[:last_activity])) < session_timeout
      @current_user = User.find_by(id: session[:user_id], verified: 1, deleted: 0)
    elsif session[:user_id]
      # Session expired - user exists but timed out
      @current_user = nil
    else
      @current_user = nil
    end

    @current_user = nil if @current_user && session[:credential_version] != @current_user.credential_version
    @current_user
  end

  # Update session activity - call this after successful authentication/authorization
  def update_session_activity
    if session[:user_id] && @current_user
      session[:last_activity] = Time.current
      request.session_options[:expire_after] = REMEMBER_TIMEOUT if session[:remember]
    end
  end

  # Clean up expired session - call this in a before_action if needed
  def cleanup_expired_session
    if session[:user_id] && session[:last_activity] &&
       (Time.current - parse_session_time(session[:last_activity])) >= session_timeout
      reset_user_session
    end
  end

  # User authentication system compatibility
  def user?
    current_user.present?
  end

  # Set current user in session
  def set_current_user(user, remember: false)
    reset_session # Prevent session fixation
    session[:user_id] = user.id
    if remember
      session[:remember] = true
      request.session_options[:expire_after] = REMEMBER_TIMEOUT
    end
    session[:last_activity] = Time.current
    session[:credential_version] = user.credential_version
    # Admin › Users sorts by last login (bug bash 261015-09); nothing recorded it before.
    user.update_column(:logged_in_at, Time.current)
    @current_user = user
  end

  # Clear user session
  def reset_user_session
    session.delete(:user_id)
    session.delete(:last_activity)
    session.delete(:credential_version)
    session.delete(:remember)
    @current_user = nil
  end

  LOCALE_COOKIE = :locale
  # The visitor's answer to the cookie banner: "accepted" or "rejected" (bug bash 261016-018).
  # Optional cookies are set only after "accepted", the strictest rule (EU/UK GDPR), for everyone.
  CONSENT_COOKIE = :cookie_consent
  CONSENT_CHOICES = %w[accepted rejected].freeze

  def optional_cookies? = cookies[CONSENT_COOKIE] == "accepted"
  def cookie_choice_made? = CONSENT_CHOICES.include?(cookies[CONSENT_COOKIE])

  # The language is remembered for a year with consent, otherwise only until the browser closes.
  def remember_locale(locale)
    cookies[LOCALE_COOKIE] = { value: locale, same_site: :lax }.merge(optional_cookies? ? { expires: 1.year } : {})
  end

  # Visits by signed-in admins and editors are staff in Admin › Visitor stats, which can leave them
  # out (bug bash 261015-02, 261108-001). The app records the browser's daily visitor key, the same
  # hash the stats make from Pingap's log, once per key; no cookie is needed. Also removes the old
  # relief_staff cookie that did this before.
  def remember_staff_visitor
    cookies.delete(:relief_staff) if cookies[:relief_staff]
    user = current_user
    return unless user && (user.priv_admin || user.priv_write) && request.get?
    key = VisitorLogIngest.visitor_key(request.remote_ip, request.user_agent.to_s, Time.current)
    return if session[:staff_visitor_key] == key
    StatStaffKey.remember(key)
    session[:staff_visitor_key] = key
  end

  # Interface language comes from the address only (Google: one URL per language): English at the
  # plain address, the others under their prefix (SiteLanguage); admin pages are English only. On a
  # first visit (no language cookie yet), a browser that prefers one of the others is sent to the
  # page's address in it once; after that the address alone decides, so the picker's plain English
  # links work. Search engines send no cookie or language and see each URL in one language.
  def switch_locale(&action)
    return I18n.with_locale(:en, &action) if admin_page?
    locale = SiteLanguage.from_path(request.path_parameters[:locale])
    preferred = browser_locale
    if locale == :en && cookies[LOCALE_COOKIE].blank? && preferred && preferred != :en &&
       request.get? && request.format.html? && !request.xhr? && localized_page?(preferred)
      remember_locale(preferred.to_s)
      return redirect_to(localized_path(preferred))
    end
    remember_locale(locale.to_s) if request.get? && cookies[LOCALE_COOKIE] != locale.to_s
    I18n.with_locale(locale, &action)
  end

  # This page's address in the given language, with the given query.
  def localized_path(locale, query = request.query_parameters)
    path = SiteLanguage.prefixed(SiteLanguage.unprefixed(request.path), locale)
    query.present? ? "#{path}?#{query.to_query}" : path
  end
  helper_method :localized_path

  def admin_page? = controller_path == "admin" || controller_path.start_with?("admin/")

  # The browser's first language we offer, from Accept-Language ("es-MX,es;q=0.9,en;q=0.8" -> :es).
  def browser_locale
    request.headers["Accept-Language"].to_s.split(",").filter_map { |part| part.split(";").first.to_s.strip.first(2).downcase.presence }
           .lazy.filter_map { |code| SiteLanguage.for_browser(code) }.first
  end

  # Whether this address has a version in that language (not error pages or addresses outside the locale scope).
  def localized_page?(locale)
    return false if controller_path == "errors"
    Rails.application.routes.recognize_path(localized_path(locale, {}), method: :get)[:locale] == SiteLanguage.path(locale)
  rescue ActionController::RoutingError
    false
  end
  helper_method :admin_page?

  # Links keep the page's language. The key is always given (nil for English) so that path helpers
  # called with a record, like edit_user_path(user), don't take it as the locale.
  def default_url_options
    { locale: (SiteLanguage.path(I18n.locale) unless admin_page?) }
  end

  # "1,204 facilities · exported October 11, 2026 · <list address>" for the top of a list download.
  def export_subtitle(count, noun)
    list_url = request.original_url.sub(/\.xlsx(?=\?|\z)/, "")
    total = t("exports.count.#{noun}", count: count, default: helpers.pluralize(count, noun)).sub(count.to_s, helpers.number_with_delimiter(count))
    size = if count > ListSpreadsheet::MAX_ROWS
      t("exports.first_rows", limit: helpers.number_with_delimiter(ListSpreadsheet::MAX_ROWS), total: total)
    else
      total
    end
    [ size, t("exports.exported_on", date: I18n.l(Date.current, format: :long)), list_url ].join(" · ")
  end

  def login_required
    if !protect?(action_name)
      return true
    end

    if user? && authorize?(current_user)
      return true
    end

    store_location
    access_denied
    false
  end

  # Visitors sign in; signed-in users without permission get a 403 page instead of the login form.
  def access_denied
    return redirect_to(controller: "/user", action: "login") unless current_user
    flash.delete(:message)
    render_forbidden(denied_facility)
  end

  # 403 page with a way back to the facility and a way to suggest a change; plain 403 for JSON and XHR.
  def render_forbidden(shelter = nil)
    if request.format.html? && !request.xhr?
      @denied_shelter = shelter
      render "errors/forbidden", status: :forbidden
    else
      head :forbidden
    end
  end

  # The facility a denied write was about, for the 403 page's links.
  def denied_facility
    case params[:controller]
    when "shelters" then Shelter.find_by(id: params[:id])
    when "conditions" then params[:shelter].present? ? Shelter.find_by(id: params[:shelter]) : Condition.find_by(id: params[:id])&.shelter
    end
  end

  # A same-site path to come back to after signing in or out (never another host, never the account pages).
  def safe_return_path(path)
    path = path.to_s
    path if path.start_with?("/") && !path.start_with?("//") && !path.include?("\\") && !path.start_with?("/user/") && path.size <= 2000
  end

  def store_location
    session[:return_to] = request.original_url
  end

  def redirect_back_or_default(default)
    if session[:return_to].nil?
      redirect_to default
    else
      redirect_to session[:return_to]
      session[:return_to] = nil
    end
  end

  # Authorization system
  PRIV_TABLE = {
    read: {
      list: [ :shelters, :conditions, :items, :categories, :facilities, :searches, :map, :campaigns ],
      networks: [ :campaigns ],
      facilities: [ :map, :"api/resources" ],
      details: [ :map ],
      availability: [ :"api/resources" ],
      facility: [ :"api/resources" ],
      locate: [ :map ],
      reverse: [ :map ],
      listall: [ :conditions ],
      show: [ :shelters, :conditions, :items, :categories, :campaigns ],
      # Facility managers only; the controller checks the facility.
      create: [ :campaign_memberships ],
      destroy: [ :campaign_memberships ],
      matches: [ :conditions ],
      filter: [ :facilities, :conditions ],
      new: [ :searches ],
      post: [ :searches ],
      expand: [ :items ]
    },
    new_shelters: {
      new: [ :shelters ],
      create: [ :shelters ],
      check_address: [ :shelters ]
    },
    write: {
      check_address: [ :shelters ],
      # Campaigns too, like facilities; deleting one stays with admins (bug bash 261023-001).
      new: [ :shelters, :conditions, :items, :categories, :"admin/campaigns" ],
      create: [ :shelters, :conditions, :items, :categories, :"admin/campaigns" ],
      edit: [ :shelters, :conditions, :items, :categories, :"admin/campaigns" ],
      update: [ :shelters, :conditions, :items, :categories, :"admin/campaigns" ],
      add_facility: [ :"admin/campaigns" ],
      remove_facility: [ :"admin/campaigns" ],
      destroy: [ :conditions ],
      quickedit: [ :shelters ],
      quickupdate: [ :shelters ],
      map_status: [ :shelters ],
      relocate: [ :shelters ],
      # Data quality for everyone with write access (bug bash 261019-003).
      data_quality: [ :admin ],
      data_quality_check: [ :admin ]
    },
    admin: {
      list: [ :resources, :faq_entries, :faq_categories, :admin, :"admin/users", :"admin/activity", :"admin/stats" ],
      facilities_export: [ :admin ],
      show: [ :resources, :faq_entries, :faq_categories ],
      new: [ :resources, :faq_entries, :faq_categories, :"admin/users" ],
      create: [ :resources, :faq_entries, :faq_categories, :"admin/users" ],
      edit: [ :resources, :faq_entries, :faq_categories, :"admin/users", :"admin/settings" ],
      update: [ :resources, :faq_entries, :faq_categories, :"admin/users", :"admin/settings" ],
      destroy: [ :shelters, :items, :categories, :resources, :faq_entries, :faq_categories ],
      up: [ :faq_entries, :faq_categories ],
      down: [ :faq_entries, :faq_categories ],
      backups: [ :admin ],
      download_backup: [ :admin ],
      request_backup: [ :admin ],
      mail: [ :admin ],
      facility_colors: [ :admin ],
      update_facility_colors: [ :admin ],
      admin: [ :categories ],
      # Admin::UsersController (its index is checked as :list)
      add_facility: [ :"admin/users" ],
      remove_facility: [ :"admin/users" ],
      # Admin::CampaignsController: many facilities at once (bug bash 261204-003)
      add_facilities: [ :"admin/campaigns" ],
      new_batch: [ :"admin/users" ],
      export: [ :"admin/users" ],
      create_batch: [ :"admin/users" ],
      deactivate_matching: [ :"admin/users" ]
    }
  }

  def protect?(action, controller = params[:controller])
    controller = controller.to_sym
    action = action.to_sym
    action = :list if action == :index

    if (controller == :about) || (controller.to_s.split("/")[0] == "quick" && %i[list categories].include?(action)) ||(PRIV_TABLE[:read][action] && PRIV_TABLE[:read][action].include?(controller))
      logger.info("User #{current_user ? current_user.login : '(anonymous)'} authorized for #{controller}/#{action} from #{request.remote_ip} at #{Time.current}")
      return false
    end

    true
  end

  def authorize?(user)
    controller = params[:controller].to_sym
    action = params[:action].to_sym
    if is_authorized_for?(user, controller, action)
      logger.info("User #{user.login} authorized for #{controller}/#{action} from #{request.remote_ip} at #{Time.current}")
      true
    else
      logger.info("User #{user.login} DENIED for #{controller}/#{action} from #{request.remote_ip} at #{Time.current}")
      false
    end
  end

  PRIV_ACCESSORS = {
    read: :priv_read,
    new_shelters: :priv_new_shelters,
    read_sensitive: :priv_read_sensitive,
    write: :priv_write,
    admin: :priv_admin
  }.freeze

  # Whether this account may open a page (GET), by the same rules as visiting it: used for the
  # page remembered before signing in, which may be the previous person's (bug bash 261016-027).
  def may_open?(user, url)
    uri = URI.parse(url.to_s)
    route = Rails.application.routes.recognize_path(uri.path, method: :get)
    controller, action = route[:controller].to_s, route[:action].to_s
    if controller.start_with?("admin/")
      return user.priv_admin.present? || (user.priv_write.present? && PRIV_TABLE[:write][action.to_sym]&.include?(controller.to_sym)).present?
    end
    # The site-wide rule (UserController has its own protect? for the account pages).
    return true unless ApplicationController.instance_method(:protect?).bind_call(self, action, controller)
    is_authorized_for?(user, controller.to_sym, action.to_sym, route.merge(Rack::Utils.parse_query(uri.query.to_s).symbolize_keys))
  rescue URI::InvalidURIError, ActionController::RoutingError
    false
  end

  def is_authorized_for?(user, controller, action, route_params = params)
    return true if user.priv_admin
    return true if controller == :user
    action = :list if action == :index

    PRIV_TABLE.each do |priv, perms|
      accessor = PRIV_ACCESSORS[priv]
      next unless accessor && user.public_send(accessor)
      if perms[action] && perms[action].include?(controller)
        return true
      end
    end

    # Special shelter-specific permissions
    if controller == :shelters && [ :edit, :update, :quickedit, :quickupdate, :map_status, :relocate ].include?(action)
      if Shelter.find_by_id(route_params[:id])&.users&.include?(user)
        return true
      end
    end

    if controller == :conditions
      if [ :new, :create ].include?(action)
        if Shelter.find_by_id(route_params[:shelter])&.users&.include?(user)
          return true
        end
      elsif [ :edit, :update ].include?(action)
        if Condition.find_by_id(route_params[:id])&.shelter&.users&.include?(user)
          return true
        end
      end
    end

    if controller == :loads
      if [ :new, :create ].include?(action)
        if Shelter.find_by_id(params[:srcid])&.users&.include?(user)
          return true
        end
        # Load functionality removed
      end
    end

    flash[:message] = t("controllers.application.access_denied", name: "#{user.firstname} #{user.lastname}")

    store_location
    false
  end

  # The home map opens on the whole world (not the IP country), unless the user chose a country in their profile.
  def map_start_country = current_user&.country.presence || Country::WORLDWIDE

  # Country to default new facilities and place lookups to: the signed-in user's
  # profile country, otherwise the visitor's country from their IP address, otherwise US.
  def visitor_country
    @visitor_country ||= current_user&.country.presence ||
                         (session[:ip_country] ||= IpCountryRange.country_for(request.remote_ip) || "US")
  end

  private

  # Names the visitor's browser and system and links to the browsers' own download pages, which
  # pick the right download for the device. Chrome and Brave no longer install on Windows 7 and 8;
  # on an iPhone or iPad every browser uses Safari's engine, so only a system update helps.
  def reject_unsupported_browser
    Rails.logger.warn("Unsupported browser blocked: #{request.user_agent.to_s.truncate(300).inspect}")
    browser = Browser.new(request.user_agent.to_s)
    platform = browser.platform
    @browser_name = [ browser.name, browser.version ].compact_blank.join(" ") unless browser.unknown?
    @system_name, @platform_case =
      if platform.windows_xp? || platform.windows_vista? then [ platform.windows_xp? ? "Windows XP" : "Windows Vista", :too_old ]
      elsif platform.windows7? || platform.windows8? || platform.windows8_1? then [ platform.windows7? ? "Windows 7" : "Windows 8", :old_windows ]
      elsif platform.ios? then [ "iOS #{platform.version}".strip, :ios ]
      elsif platform.unknown? then [ nil, :any ]
      else [ platform.windows? ? "Windows" : platform.name, :any ]
      end
    render "errors/unsupported_browser", layout: false, status: :not_acceptable
  end

  def set_security_headers
    response.set_header("X-Frame-Options", "DENY")
    response.set_header("X-Content-Type-Options", "nosniff")
    response.set_header("X-XSS-Protection", "1; mode=block")
    response.set_header("Referrer-Policy", "strict-origin-when-cross-origin")
    response.set_header("Strict-Transport-Security", "max-age=31536000; includeSubDomains") if request.ssl?
  end

  def valid_url?(url)
    return false if url.blank?
    uri = URI.parse(url)
    uri.is_a?(URI::HTTP) || uri.is_a?(URI::HTTPS)
  rescue URI::InvalidURIError
    false
  end

  # Helper method to safely parse session timestamps that might be stored as strings
  def parse_session_time(time_value)
    return time_value if time_value.is_a?(Time)
    return Time.parse(time_value.to_s) if time_value
    Time.current # fallback to current time if invalid
  rescue ArgumentError
    Time.current # fallback if parsing fails
  end
end
