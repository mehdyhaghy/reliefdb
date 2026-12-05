# Interface languages: English at the plain addresses, the others under their own prefix (Google:
# one URL per language). The tag is the page's lang and hreflang; Spanish is Latin American (es-419).
module SiteLanguage
  ALL = {
    en: { path: nil, tag: "en", name: "English" },
    es: { path: "es", tag: "es-419", name: "Español" },
    fr: { path: "fr", tag: "fr", name: "Français" },
    "pt-BR": { path: "pt-br", tag: "pt-BR", name: "Português" }
  }.freeze
  LOCALES_BY_PATH = ALL.filter_map { |locale, language| [ language[:path], locale ] if language[:path] }.to_h.freeze
  PREFIX = %r{\A/(?:#{LOCALES_BY_PATH.keys.join("|")})(?=/|\z)}
  ROUTE = /#{LOCALES_BY_PATH.keys.join("|")}/

  def self.from_path(segment) = LOCALES_BY_PATH.fetch(segment.to_s, :en)
  def self.path(locale) = ALL.dig(locale.to_sym, :path)
  def self.tag(locale) = ALL.dig(locale.to_sym, :tag) || locale.to_s

  # Our language for a browser language code ("pt" -> :"pt-BR", the only Portuguese we have).
  def self.for_browser(code) = ALL.keys.find { |locale| locale.to_s.downcase.split("-").first == code }

  # This address with its language prefix removed ("/pt-br/about" -> "/about").
  def self.unprefixed(path) = path.sub(PREFIX, "").presence || "/"

  # The address in the given language ("/about", :es -> "/es/about").
  def self.prefixed(path, locale)
    prefix = path(locale)
    prefix ? "/#{prefix}#{path.delete_suffix("/")}" : path
  end
end
