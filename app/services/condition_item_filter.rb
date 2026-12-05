# Item filter for an Availability/Needs category page: which items can be chosen,
# their short labels and result counts, and which ones are selected (item_ids param).
class ConditionItemFilter
  MAX_SELECTED = 100

  Option = Struct.new(:id, :name, :label, :group, :count, :selected, keyword_init: true)

  # Integer ids from item_ids[]=1&item_ids[]=2 or item_ids=1,2; anything else is ignored.
  def self.parse_ids(raw)
    Array(raw).flat_map { |value| value.to_s.split(",") }.map(&:strip)
              .select { |value| value.match?(/\A\d{1,10}\z/) }.map(&:to_i).uniq.first(MAX_SELECTED)
  end

  attr_reader :options, :selected_ids

  def initialize(items:, selected_ids:, condition_type: nil, include_closed: false)
    @selected_ids = selected_ids
    @include_closed = include_closed
    @options = build_options(items, condition_type)
  end

  def groups
    options.group_by(&:group).sort_by { |group, _| [ group ? 1 : 0, group.to_s.downcase ] }
  end

  def selected_options
    by_id = options.index_by(&:id)
    selected_ids.filter_map { |id| by_id[id] }
  end

  def summary
    count = selected_ids.size
    count.zero? ? I18n.t("condition_item_filter.all") : I18n.t("condition_item_filter.selected", count: count)
  end

  private

  def build_options(items, condition_type)
    counts = Condition.joins(:shelter).where(item_id: Item.expand_any_all(items.map(&:id)))
    counts = counts.where(type: condition_type) if condition_type
    counts = counts.merge(Shelter.not_closed) unless @include_closed
    counts = counts.group(:item_id).count
    heads = items.map { |item| head_of(item.name) }.compact.tally
    items.map do |item|
      head = head_of(item.name)
      grouped = head && heads[head] > 1
      label = grouped ? item.name.split(",", 2).last.strip : item.name.strip
      ids = item.any_all? ? Item.expand_any_all([ item.id ]) : [ item.id ]
      Option.new(id: item.id, name: item.name.strip, label: label.sub(Item::ANY_ALL, " (all types)").squish,
                 group: grouped ? head : nil, count: ids.sum { |id| counts.fetch(id, 0) },
                 selected: selected_ids.include?(item.id))
    end.select { |option| option.count.positive? || option.selected } # items with no results only lead to an empty page
       .sort_by { |option| [ option.group.to_s.downcase, option.label.downcase ] }
  end

  # "Food Distribution, Food Pantry" -> "Food Distribution"
  def head_of(name)
    head, rest = name.to_s.split(",", 2)
    head.strip if rest.present? && head.present?
  end
end
