# Grid headers in the visitor's language, translated once per language. List rows look a header
# up for every cell, so translating them on each call cost thousands of I18n lookups a page.
module GridColumnNames
  extend ActiveSupport::Concern

  class_methods do
    def col_names
      return translate_col_names if Rails.configuration.enable_reloading
      (@col_names ||= Concurrent::Map.new).compute_if_absent(I18n.locale) { translate_col_names.freeze }
    end

    private

    def translate_col_names
      self::COL_KEYS.zip(self::COL_NAMES).map { |key, english| I18n.t(key, scope: self::COL_SCOPE, default: english).freeze }
    end
  end
end
