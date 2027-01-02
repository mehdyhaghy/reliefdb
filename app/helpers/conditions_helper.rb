module ConditionsHelper
  # [[category name, [item ids]], ...] for the folded groups of "Add several items": categories by
  # name, items in the order given, and items without a category the user can see in a last group.
  def item_category_groups(items)
    groups = Hash.new { |hash, category| hash[category] = [] }
    loose = []
    items.each do |item|
      categories = item.visible_categories(current_user)
      categories.each { |category| groups[category] << item.id }
      loose << item.id if categories.empty?
    end
    named = groups.sort_by { |category, _| category.name.upcase }.map { |category, ids| [ category.name.squish, ids ] }
    loose.any? ? named << [ t("conditions.form.no_category"), loose ] : named
  end
end
