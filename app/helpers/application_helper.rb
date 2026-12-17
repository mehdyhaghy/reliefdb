module ApplicationHelper
  # Where a header "Find support" link goes: "type:<facility type>" opens the Facilities list of that
  # type (bug bash 261016-029); any other term lists available items in categories containing it.
  def quick_link_target(term)
    if (type = term[/\Atype:\s*(.+)/i, 1]) && Shelter::FacilityType.levels.value?(type.strip)
      { controller: "/facilities", action: "list", types: { type.strip => "1" }, types_submitted: "1" }
    else
      { controller: "/conditions", action: "list", grid_filters: { "categories.name" => { filterType: "text", type: "contains", filter: term } }.to_json, avail_need: "Surplus" }
    end
  end

  ICON_DIR = Rails.root.join("app/assets/icons")
  ICON_BODIES = Hash.new do |cache, name|
    file = ICON_DIR.join("#{name}.svg")
    raise ArgumentError, "Unknown icon: #{name}" unless /\A[a-z0-9-]+\z/.match?(name) && file.file?
    cache[name] = file.read[%r{<svg[^>]*>(.*)</svg>}m, 1].gsub(%r{<path stroke="none"[^>]*/>}, "").squish
  end

  # Contact page feedback form, prefilled with the facility's name and link, for people who can't edit it.
  def suggest_change_path(shelter = nil)
    message = t("shared.suggest_change.message", name: shelter.name, url: shelter_url(shelter)) if shelter
    contact_about_index_path(message: message, anchor: "feedback")
  end

  # Date a record was last updated, e.g. "Jan 25, 2025" (full date in the tooltip). The Last Update
  # column of lists passes format: :numeric for a short "1/25/25", in the language's day/month order.
  def updated_stamp(time, format: :grid)
    return tag.span(t("helpers.application.not_recorded"), class: "muted") if time.blank?
    tag.time(l(time.to_date, format: format), datetime: time.to_date.iso8601, title: t("records.updated_on", date: l(time, format: :long)))
  end

  AVATAR_COLORS = %w[#17665b #1a73e8 #8e24aa #d93025 #e37400 #188038 #c2185b #5f6368 #00838f #6d4c41].freeze

  # Initials for the account avatar: first and last name ("MH"), else the login's first letters.
  def user_initials(user)
    initials = [ user.firstname, user.lastname ].map { |part| part.to_s.strip[0] }.compact.join
    (initials.presence || user.login.to_s.first(2)).upcase
  end

  # A stable color per user, like Gmail's letter avatars.
  def avatar_color(user)
    AVATAR_COLORS[Zlib.crc32(user.login.to_s) % AVATAR_COLORS.size]
  end

  # First name of the user who last changed a record (username if none); shown to
  # signed-in users only. Last names and login names are not shown.
  def editor_name(user)
    return "" unless current_user && user
    user.firstname.to_s.strip.split.first.presence || user.login.to_s
  end

  # Absolute URL on this site: PUBLIC_SITE_URL when configured, otherwise the host
  # serving the request (so links follow wherever the site is deployed).
  # Admin-edited site settings (cached; defaults until an admin saves them).
  def site_settings
    @site_settings ||= SiteSetting.current
  end

  def site_url(path = "")
    "#{ENV["PUBLIC_SITE_URL"].presence&.delete_suffix("/") || request.base_url}#{path}"
  end

  # Imported text and pages link to the domains this database used to run on;
  # point those links at the current site.
  def localize_site_links(text)
    rewritten = LegacySiteLinks.rewrite(text, site_url)
    text.html_safe? ? rewritten.html_safe : rewritten
  end

  # Typed web addresses become links (simple_format sanitizes the result); addresses already
  # inside a link are left alone, and trailing punctuation stays outside the link.
  WEB_ADDRESS = %r{(?<![="'>/\w])(?:https?://|www\.)[^\s<>"']+}i
  def link_web_addresses(text)
    linked = text.to_s.gsub(WEB_ADDRESS) do |match|
      url = match.sub(/[.,;:!?)\]]+\z/, "")
      rest = match.delete_prefix(url)
      href = url.match?(%r{\Ahttps?://}i) ? url : "https://#{url}"
      %(<a href="#{ERB::Util.html_escape(href)}" rel="nofollow noopener">#{ERB::Util.html_escape(url)}</a>#{rest})
    end
    text.html_safe? ? linked.html_safe : linked
  end

  # The page's query parameters for building links back to it, without the keys url_for treats
  # as URL options: "?host=evil.example" must not turn our own links into links to another site.
  def link_query_parameters
    request.query_parameters.except(*ActionDispatch::Routing::RouteSet::RESERVED_OPTIONS.map(&:to_s))
  end

  # Interface strings for the page's JavaScript (read by the ui_strings module).
  def ui_strings_tag
    json_script_tag("ui-strings", t("js", default: {}))
  end

  # Data for page scripts as <script type="application/json" id="...">, read with JSON.parse.
  def json_script_tag(id, data)
    tag.script(json_escape(data.to_json).html_safe, type: "application/json", id: id)
  end

  ADMIN_PAGE_TAGS = (Rails::HTML5::SafeListSanitizer.allowed_tags.to_a + %w[table thead tbody tr th td s u]).freeze

  # Sanitized admin-authored HTML (Quickstart). Older pages start at h1, so their headings move
  # down one level below the page h1; the editor already writes h2 and below.
  def admin_page_html(html)
    safe = sanitize(localize_site_links(html.to_s), tags: ADMIN_PAGE_TAGS).to_str
    safe = safe.gsub(%r{<(/?)h([1-5])\b}i) { "<#{$1}h#{$2.to_i + 1}" } if safe.match?(/<h1\b/i)
    safe.html_safe
  end

  # A page section admins can rewrite (bug bash 261019-004): their text in this language, else the
  # built-in one, with an edit link for admins.
  def editable_text(key)
    saved = PageText.body_for(key)
    body = saved ? admin_page_html(saved) : render("about/texts/#{key}")
    return body unless current_user&.priv_admin
    # A button above the text, where admins look first (bug bash 261020-006).
    edit = link_to(edit_page_text_path(key), class: "btn btn-secondary btn-small") { safe_join([ icon("pencil"), " ", t("page_texts.edit_link") ]) }
    safe_join([ tag.p(edit, class: "content-edit"), body ])
  end

  # Public contact address for the site administrators (ADMIN_EMAIL), never the no-reply sender.
  def admin_email
    UserSystem::CONFIG[:admin_email]
  end

  # Inline Tabler icon (MIT, app/assets/icons). Decorative unless a label is given.
  def icon(name, label: nil, class: nil)
    css = [ "icon", binding.local_variable_get(:class) ].compact.join(" ")
    aria = label ? %(role="img" aria-label="#{ERB::Util.html_escape(label)}") : 'aria-hidden="true"'
    %(<svg xmlns="http://www.w3.org/2000/svg" class="#{ERB::Util.html_escape(css)}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" focusable="false" #{aria}>#{ICON_BODIES[name.to_s]}</svg>).html_safe
  end

  # A short link (host and path, no scheme) for a list cell; blank when the address is not a web link.
  def website_link(url)
    return "" unless valid_url?(url)
    link_to(url.sub(%r{\Ahttps?://(www\.)?}i, "").chomp("/").truncate(40), url, target: "_blank", rel: "noopener noreferrer")
  end

  # A visitor-typed website; a bare host gets https://. Anything that is not a web link stays plain text.
  def suggested_website_link(website)
    url = website.to_s.strip
    url = "https://#{url}" unless url.match?(%r{\Ahttps?://}i)
    return website.to_s.truncate(60) unless valid_url?(url)
    link_to(website.to_s.truncate(60), url, target: "_blank", rel: "noopener noreferrer nofollow")
  end

  def valid_url?(url)
    return false if url.blank?
    uri = URI.parse(url)
    uri.is_a?(URI::HTTP) || uri.is_a?(URI::HTTPS)
  rescue URI::InvalidURIError
    false
  end

  # Legacy state_select helper for disaster relief application
  def state_select(use_session_filter = true)
    # Get unique states from database, plus common US states
    db_states = Shelter.distinct.pluck(:state).compact.reject(&:blank?).sort
    common_states = %w[AL AK AZ AR CA CO CT DE FL GA HI ID IL IN IA KS KY LA ME MD MA MI MN MS MO MT NE NV NH NJ NM NY NC ND OH OK OR PA RI SC SD TN TX UT VT VA WA WV WI WY]
    all_states = ([ "All" ] + db_states + common_states).uniq.sort
    all_states = all_states.reject { |s| s == "All" }.unshift("All") # Move "All" to front

    selected_state = if use_session_filter
                      params[:state] || "All"
    else
                      "All"
    end

    select_tag("state", options_for_select(all_states.map { |s| [ s, s ] }, selected_state),
               {
                 class: "modern-select",
                 data: { action: "change->filter#selectState", url: url_for(controller: "/facilities", action: "list") }
               })
  end

  # Helper to handle empty table cells
  def no_empty_cell(value)
    if value.blank?
      "&nbsp;".html_safe
    else
      h(value)
    end
  end

  # Helper to display text with label (for shelter show page)
  # Labelled value; multi-line text keeps its line breaks. Blank values and fields
  # hidden from the current user ("(hidden)") are omitted.
  def text_with_label(label, value, _options = {})
    return "" if value.blank? || value.to_s == "0" || value == "(hidden)"
    content_tag(:div, class: "info-field") do
      content_tag(:span, label, class: "info-label") +
        content_tag(:span, value.html_safe? ? value : safe_join(value.to_s.split(/\r?\n/), tag.br), class: "info-value")
    end
  end

  # Text formatting helper - formats text with line breaks
  def tf(text)
    return "" if text.blank?
    simple_format(h(text))
  end

  # Display history for an object (placeholder implementation)
  # Recent change history of a record (facility, need, available item), shown to
  # signed-in users. Legacy entries contain HTML fragments, so only bold text and
  # line breaks are kept.
  def record_history(record, limit: 10)
    return "" unless current_user && record
    entries = History.where(objtype: record.class.name, objid: record.id).includes(:updated_by_user).order(timestamp: :desc).limit(limit).to_a
    return "" if entries.empty?
    tag.details(class: "history") do
      tag.summary(t("helpers.application.change_history")) + tag.ol(class: "history-list") do
        safe_join(entries.map do |entry|
          tag.li do
            tag.span(safe_join([ updated_stamp(entry.timestamp), editor_name(entry.updated_by_user).presence ].compact, " · "), class: "history-meta") +
              tag.div(sanitize(entry.update_desc.to_s, tags: %w[b strong br], attributes: []), class: "history-desc")
          end
        end)
      end
    end
  end

  def t_begin(table_id, columns)
    content_tag(:table, "", id: table_id, class: "data-grid").html_safe
  end

  # Legacy cond_sort_form helper (simplified version without state combobox)
  def cond_sort_form(model_name)
    content_tag(:div, class: "sort-form") do
      content_tag(:span, t("helpers.application.sort_label")) +
      link_to(t("helpers.application.sort_by_date"), "#", class: "sort-link") + " | " +
      link_to(t("helpers.application.sort_by_type"), "#", class: "sort-link")
    end
  end

  # Helper to display information source explanation text
  def info_source_explanation
    content_tag(:div, class: "info-source-help") do
      content_tag(:small, t("helpers.application.info_source_explanation"))
    end
  end
end
