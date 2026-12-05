xml.instruct! :xml, version: "1.0", encoding: "UTF-8"
xml.sitemapindex xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9" do
  @sitemaps.each do |name, last|
    xml.sitemap do
      xml.loc "#{seo_origin}/sitemaps/#{name}.xml"
      xml.lastmod last.utc.iso8601 if last
    end
  end
end
