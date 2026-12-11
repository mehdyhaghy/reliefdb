# Sitemaps for search engines, built from the live data. /sitemap.xml is an index of smaller
# sitemaps (Google: at most 50,000 addresses each): the main pages, campaigns and networks, and
# the public facility pages in chunks. Every page is listed in each interface language (SiteLanguage),
# each naming all versions and x-default (hreflang). lastmod is given only where it is real: when a
# facility or campaign last changed.
class SitemapsController < ApplicationController
  skip_before_action :login_required
  # Crawlers always get robots.txt and the sitemaps: a refused robots.txt makes some stop crawling.
  skip_before_action :limit_crawler

  PAGES = [ "/", "/facilities/list", "/conditions/list", "/conditions/listall", "/categories/list", "/items/list",
            "/about", "/about/help", "/about/faq", "/about/contact", "/about/donate", "/campaigns", "/networks" ].freeze
  # Facilities per sitemap; one address per language each stays under the 50,000-address limit.
  FACILITIES_PER_SITEMAP = 12_000

  def index
    @sitemaps = [ [ "pages", nil ], [ "campaigns", campaign_lastmods.values.compact.max ] ]
    facility_chunks.each_with_index { |(_, last), i| @sitemaps << [ "facilities-#{i + 1}", last ] }
    expires_in 1.hour, public: true
    render formats: :xml, layout: false
  end

  def show
    @entries = case params[:name].to_s
    when "pages" then PAGES.map { |path| [ path, nil ] }
    when "campaigns" then campaign_lastmods.map { |slug, last| [ "/campaigns/#{slug}", last ] }
    when /\Afacilities-(\d+)\z/ then facility_entries($1.to_i) || (return head(:not_found))
    else return head(:not_found)
    end
    expires_in 1.hour, public: true
    render :urlset, formats: :xml, layout: false
  end

  def robots
    render plain: "User-agent: *\nAllow: /\nSitemap: #{view_context.seo_origin}/sitemap.xml\n"
  end

  private

  # What a visitor can open: not closed, not archived, not private households or training records.
  def public_facilities
    Shelter.not_closed.where("COALESCE(shelters.facility_type, 0) NOT IN (?)", MapController::PRIVATE_TYPES)
  end

  def facility_lastmod_sql = "GREATEST(shelters.updated_at, COALESCE(shelters.cond_updated_at, shelters.updated_at))"

  # [first id, last change] per chunk of FACILITIES_PER_SITEMAP, in id order.
  def facility_chunks
    @facility_chunks ||= public_facilities.order(:id).pluck(:id, Arel.sql(facility_lastmod_sql))
                                          .each_slice(FACILITIES_PER_SITEMAP).map { |rows| [ rows.first[0], rows.filter_map(&:last).max ] }
  end

  def facility_entries(number)
    return nil unless number.between?(1, facility_chunks.size)
    public_facilities.where(id: facility_chunks[number - 1][0]..).order(:id).limit(FACILITIES_PER_SITEMAP)
                     .pluck(:id, Arel.sql(facility_lastmod_sql)).map { |id, last| [ "/shelters/#{id}", last ] }
  end

  # Campaigns and networks anyone can see, with their latest change (the campaign or a membership).
  def campaign_lastmods
    @campaign_lastmods ||= Campaign.where(editors_only: false).left_joins(:memberships).group(:slug).order(:slug)
                                   .pluck(:slug, Arel.sql("GREATEST(MAX(campaigns.updated_at), MAX(campaign_memberships.updated_at))")).to_h
  end
end
