xml.instruct! :xml, version: "1.0", encoding: "UTF-8"
# Each page in every interface language (SiteLanguage); every entry names all versions and x-default (hreflang).
xml.urlset xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9", "xmlns:xhtml" => "http://www.w3.org/1999/xhtml" do
  @entries.each do |path, last|
    versions = SiteLanguage::ALL.keys.to_h { |locale| [ SiteLanguage.tag(locale), "#{seo_origin}#{SiteLanguage.prefixed(path, locale)}" ] }
    versions.each_value do |url|
      xml.url do
        xml.loc url
        xml.lastmod last.utc.iso8601 if last
        versions.each { |lang, href| xml.tag! "xhtml:link", rel: "alternate", hreflang: lang, href: href }
        xml.tag! "xhtml:link", rel: "alternate", hreflang: "x-default", href: versions["en"]
      end
    end
  end
end
