class Search < ApplicationRecord
  # Saved searches per account (the old site's limit was 150).
  MAX_PER_USER = 1000
  # Saved searches from the legacy application are tagged with the top-level
  # HashWithIndifferentAccess constant; permit it alongside safe YAML types.
  module SaveDataCoder
    PERMITTED = [ "HashWithIndifferentAccess", ActiveSupport::HashWithIndifferentAccess, Symbol, Date, Time ].freeze

    def self.load(yaml)
      return if yaml.blank?
      YAML.safe_load(yaml, permitted_classes: PERMITTED, aliases: true)
    end

    def self.dump(data)
      YAML.dump(data)
    end
  end

  belongs_to :user
  serialize :save_data, coder: SaveDataCoder

  # The list(s) a saved search opens in. Newer searches record their list; older ones from the
  # legacy site belong to availability/needs when they chose a category or item.
  def lists
    data = save_data.is_a?(Hash) ? save_data.with_indifferent_access : {}
    return [ data[:from].to_s ] if data[:from].present?
    chosen = %i[item category].any? { |key| data[key].present? && data[key].to_s != "All" }
    chosen ? %w[conditions] : %w[facilities conditions]
  end
end
