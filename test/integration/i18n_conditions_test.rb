require "test_helper"

# Availability/Needs and the item pages in Spanish: interface text is
# translated, while item and category names stay exactly as stored.
class I18nConditionsTest < ActionDispatch::IntegrationTest
  setup do
    @category = Category.create!(name: "Meals")
    @item = Item.create!(name: "Hot Meals, Bottled Water").tap { |i| @category.items << i }
    Surplus.create!(shelter: Shelter.first, item: @item, surplus_individual: 4)
  end

  def category_list(locale)
    get(locale.to_s == "es" ? "/es/conditions/list" : "/conditions/list", params: { avail_need: "Surplus",
      grid_filters: { "categories.name" => { filterType: "text", type: "equals", filter: "Meals" } }.to_json })
    assert_response :success
  end

  test "the Availability/Needs list in English is unchanged" do
    get "/conditions/listall"
    assert_response :success
    assert_select "h1#conditions-grid-title", text: "Availability/Needs"
    assert_select ".page-description", text: /Connect available supplies and services with local needs\./
  end

  test "the Availability/Needs list in Spanish" do
    get "/es/conditions/listall"
    assert_response :success
    assert_select "h1#conditions-grid-title", text: "Disponibles/Necesidades"
    assert_select ".page-description .eyebrow", text: "Coordinación de recursos"
    assert_select "caption .center", text: /Disponibles\/Necesidades/
  end

  test "a category page translates the title and filter, not the item names" do
    category_list("es")
    assert_select "h1#conditions-grid-title", text: "Disponibles/Necesidades - Comidas"
    assert_select ".item-filter-summary", text: /Artículos:\s*Todos/
    assert_select ".item-filter-actions button", text: "Aplicar"
    assert_select ".item-filter-option[title='Hot Meals, Bottled Water']"
    assert_includes response.body, "Hot Meals, Bottled Water"

    category_list("en")
    assert_select "h1#conditions-grid-title", text: "Availability/Needs - Meals"
    assert_select ".item-filter-summary", text: /Items:\s*All/
  end

  test "the item list in Spanish keeps item and category names" do
    get "/es/items/list", params: { alphabetical: 1 }
    assert_response :success
    assert_select "h1", text: "Categorías/Artículos"
    assert_select "th", text: "Nombre del artículo"
    assert_select "a", text: "Ver artículos por categoría"
    assert_select "td.item-name a", text: "Hot Meals, Bottled Water"
    assert_select "td.item-category", text: /Meals/

    get "/es/items/list", params: { view: "categories" }
    assert_response :success
    assert_select "#collapse-categories", text: "Contraer todo"
    assert_select "#category-search[placeholder=?]", "Buscar categorías…"
    assert_select ".hierarchy-name", text: "Meals"
  end
end
