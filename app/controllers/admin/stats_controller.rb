# Admin-only visitor statistics read from Pingap's access log (VisitorLogIngest): visitors,
# visits and page views over a chosen date range, compared with the period before it.
module Admin
  class StatsController < ApplicationController
    def index
      @title = t("admin.stats.index.title")
      @report = VisitorStatsReport.new(params.permit(:range, :from, :to, :staff)).load
      @page_names = page_names(@report.top_pages.map(&:first) + @report.entry_pages.map(&:first))
    end

    private

    # Facility, campaign and item names for their page paths.
    def page_names(paths)
      ids = ->(prefix) { paths.filter_map { |path| path[%r{\A/#{prefix}/(\d+)\z}, 1]&.to_i } }
      names = {}
      Shelter.unscoped.where(id: ids.call("shelters")).pluck(:id, :name).each { |id, name| names["/shelters/#{id}"] = name }
      Item.unscoped.where(id: ids.call("items")).pluck(:id, :name).each { |id, name| names["/items/#{id}"] = name }
      slugs = paths.filter_map { |path| path[%r{\A/campaigns/([^/]+)\z}, 1] }
      Campaign.where(slug: slugs).pluck(:slug, :name).each { |slug, name| names["/campaigns/#{slug}"] = name }
      names
    end
  end
end
