require "test_helper"

# Every interface string in English must exist in Spanish, and the reverse
# (no leftovers). Interface text only: what people enter is never translated.
class I18nCompletenessTest < ActiveSupport::TestCase
  LOCALES = %w[en es].freeze

  def keys_for(locale)
    Dir[Rails.root.join("config/locales/**/*.yml")].each_with_object(Set.new) do |path, keys|
      data = YAML.safe_load_file(path, aliases: true) || {}
      flatten(data[locale] || {}).each { |key| keys << key }
    end
  end

  def flatten(hash, prefix = nil)
    hash.flat_map do |key, value|
      path = [ prefix, key ].compact.join(".")
      # Pluralization keys (one/other/...) differ between languages; compare their parent only.
      value.is_a?(Hash) && !(value.keys.map(&:to_s) - %w[zero one two few many other]).empty? ? flatten(value, path) : [ path ]
    end
  end

  test "every other language has exactly the English interface keys" do
    english = keys_for("en")
    %w[es fr pt-BR].each do |locale|
      other = keys_for(locale)
      assert_empty (english - other).to_a.sort, "missing in #{locale}"
      assert_empty (other - english).to_a.sort, "only in #{locale}"
    end
  end

  test "interpolation variables match the English text" do
    %w[es fr pt-BR].each do |locale|
      keys_for("en").each do |key|
        en = I18n.t(key, locale: :en, default: nil)
        other = I18n.t(key, locale: locale, default: nil)
        next unless en.is_a?(String) && other.is_a?(String)
        assert_equal en.scan(/%\{\w+\}/).sort, other.scan(/%\{\w+\}/).sort, "#{locale}.#{key}"
      end
    end
  end
end
