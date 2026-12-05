module SeoHelper
  SITE_NAME = "Relief Database".freeze
  # Public, indexable pages; their titles and descriptions are under seo.pages in the locale files.
  PUBLIC_PAGES = %w[map/index facilities/list conditions/list conditions/listall categories/list items/list
                    about/index about/help about/faq about/contact about/donate campaigns/index campaigns/networks].freeze

  def seo_title
    title = if controller_name == "shelters" && action_name == "show" && @shelter
      @shelter.name
    else
      seo_page_text(:title) || @title.presence || "#{action_name.humanize} #{controller_name.humanize}"
    end
    "#{strip_tags(title.to_s).squish} | #{site_settings.site_title}"
  end

  def seo_description
    description = if controller_name == "campaigns" && action_name == "show" && @campaign
      t("seo.campaign_description", name: @campaign.name)
    elsif controller_name == "shelters" && action_name == "show" && @shelter
      location = [ @shelter.town, @shelter.state ].compact_blank.join(", ")
      location.present? ? t("seo.facility_description_in", name: @shelter.name, location: location) : t("seo.facility_description", name: @shelter.name)
    else
      seo_page_text(:description) || t("seo.default_description", title: seo_title.delete_suffix(" | #{site_settings.site_title}"), site: site_settings.site_title)
    end
    truncate(strip_tags(description).squish, length: 160, separator: " ")
  end

  def seo_indexable?
    public_page = PUBLIC_PAGES.include?("#{controller_path}/#{action_name}") || (controller_name.in?(%w[shelters campaigns]) && action_name == "show")
    public_page && response.status == 200 && current_user.nil? && request.query_parameters.except("utm_source", "utm_medium", "utm_campaign").empty?
  end

  def seo_page_text(part)
    page = "#{controller_path}/#{action_name}"
    t("seo.pages.#{page.tr("/", "_")}.#{part}") if PUBLIC_PAGES.include?(page)
  end

  def seo_origin
    site_url
  end

  # Each page has an English address and one per other language (/es, /fr, /pt-br); the canonical is the page's own.
  def seo_canonical_url = seo_url_for(I18n.locale)

  def seo_url_for(locale)
    path = case controller_path + "/" + action_name
    when "map/index" then "/"
    when "facilities/list" then "/facilities/list"
    else SiteLanguage.unprefixed(request.path)
    end
    "#{seo_origin}#{SiteLanguage.prefixed(path, locale)}"
  end
end
