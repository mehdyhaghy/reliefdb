# Links in imported content point at the domains this database used to run on.
# Rewrite them to the current site (PUBLIC_SITE_URL), translating Rails 1 style
# "/items/show/42" paths to "/items/42".
module LegacySiteLinks
  LEGACY_ORIGIN = %r{(?<![@\w.-])(?:https?://)?(?:www\.)?(?:citizencommandcenter\.org|reliefdatabase\.org|dbase\.citizenactionteam\.org)(?=[/\s"'<)\]]|\z)}i
  SHOW_PATH = %r{/(shelters|items|categories|conditions)/show/(\d+)}

  module_function

  def rewrite(text, origin)
    return text if text.blank?
    origin = origin.to_s.delete_suffix("/")
    text.to_s.gsub(%r{#{LEGACY_ORIGIN}(/[^\s"'<)\]]*)?}) do
      path = Regexp.last_match(1).to_s.sub(SHOW_PATH) { "/#{Regexp.last_match(1)}/#{Regexp.last_match(2)}" }
      "#{origin}#{path}"
    end
  end
end
