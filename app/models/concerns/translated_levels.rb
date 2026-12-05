# Display names for a LevelSetting (facility type, status, urgency...) in the visitor's
# language. The English names in `levels` stay the stored and matched values: filter
# params, saved searches, the public API and data cleanup all compare against them, so
# only text shown to people goes through `label` (and `to_s`, which views print).
module TranslatedLevels
  def self.included(base)
    base.extend(ClassMethods)
  end

  module ClassMethods
    # levels.facility_type, levels.status, levels.urgency, ...
    def i18n_key
      @i18n_key ||= name.demodulize.underscore
    end

    def label(level)
      english = levels[level.to_i]
      return english if english.nil?
      I18n.t(english.parameterize(separator: "_", locale: :en).tr("-", "_"), scope: [ :levels, i18n_key ], default: english)
    end

    # { id => translated name }, for any subset of levels (e.g. `labels(selectable)`).
    def labels(source = levels)
      source.to_h { |id, _| [ id, label(id) ] }
    end

    # [[translated name, id], ...] for select options, sorted by the shown name.
    def options(source = levels)
      source.map { |id, _| [ label(id), id ] }.sort_by { |text, _| I18n.transliterate(text.to_s).downcase }
    end
  end

  def label
    self.class.label(to_i)
  end

  def to_s
    label
  end
end
