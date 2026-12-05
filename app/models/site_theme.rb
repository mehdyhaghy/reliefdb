# A site theme: a named set of design tokens (colors, fonts, corners, shadows).
#
# The themes live in app/assets/tailwind/themes.css, which the browser uses directly: the @theme block
# is the default theme and each :root[data-theme="key"] block overrides some of its tokens. This class
# reads the same file so admins can pick a theme and emails, which cannot use CSS variables, get the
# resolved colors.
class SiteTheme
  FILE = Rails.root.join("app/assets/tailwind/themes.css")
  DEFAULT = "relief".freeze
  # The colors shown as a theme's swatches in Site settings.
  SWATCHES = %w[color-primary color-accent color-canvas color-ink].freeze

  attr_reader :key, :tokens

  class << self
    # { "relief" => SiteTheme, ... } in file order, the default first. Re-read when the file changes.
    def all
      mtime = File.mtime(FILE)
      @all = nil unless @mtime == mtime
      @mtime = mtime
      @all ||= parse(File.read(FILE))
    end

    def keys
      all.keys
    end

    # The theme for a key, or the default one for a blank or unknown key.
    def find(key)
      all[key.to_s] || all.fetch(DEFAULT)
    end

    def parse(css)
      css = css.gsub(%r{/\*.*?\*/}m, "")
      base = declarations(css[/@theme(?:\s+static)?\s*\{(.*?)\}/m, 1])
      themes = { DEFAULT => new(DEFAULT, base) }
      css.scan(/:root\[data-theme="([a-z0-9-]+)"\]\s*\{(.*?)\}/m) do |key, body|
        themes[key] = new(key, base.merge(declarations(body)))
      end
      themes.freeze
    end

    private

    def declarations(body)
      body.to_s.scan(/(--[a-z0-9-]+)\s*:\s*([^;]+);/).to_h { |name, value| [ name, value.strip ] }
    end
  end

  def initialize(key, tokens)
    @key = key
    @tokens = tokens.freeze
  end

  def name
    I18n.t("themes.#{key}.name", default: key.humanize)
  end

  def description
    I18n.t("themes.#{key}.description", default: "")
  end

  # A token's value with var() references resolved, e.g. theme["color-primary"] => "#17665b".
  def [](token)
    resolve(tokens.fetch("--#{token}"))
  end

  def swatches
    SWATCHES.map { |token| self[token] }
  end

  private

  def resolve(value, depth = 0)
    return value if depth > 5
    value.gsub(/var\((--[a-z0-9-]+)\)/) { resolve(tokens.fetch(Regexp.last_match(1), ""), depth + 1) }
  end
end
