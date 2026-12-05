require "test_helper"

# Admin › FAQ lists questions in the public order with arrows to reorder; Delete is on the edit
# page, and the Help page is in the main menu (bug bash 261020-005, 261020-006).
class FaqAdminTest < ActionDispatch::IntegrationTest
  setup do
    FaqEntry.delete_all
    @general = FaqCategory.find(1)
    @first = FaqEntry.create!(faq_category: @general, title: "What is this site?", text: "A relief directory.")
    @second = FaqEntry.create!(faq_category: @general, title: "Who runs it?", text: "Volunteers.")
  end

  def sign_in
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
  end

  test "the list follows the FAQ order and the arrows move a question" do
    sign_in
    get list_faq_entries_path
    assert_select "h2.faq-admin-category", text: "General"
    assert_select "tbody tr", count: 2
    assert_select "#faq-entry-#{@first.id} form[action=?]", up_faq_entry_path(@first), count: 0
    assert_select "#faq-entry-#{@second.id} form[action=?]", up_faq_entry_path(@second)
    assert_select "button", text: /Delete/, count: 0

    post up_faq_entry_path(@second)
    assert_equal [ @second.id, @first.id ], @general.faq_entries.reload.map(&:id)
  end

  test "a question is deleted from its edit page" do
    sign_in
    get edit_faq_entry_path(@first)
    assert_select "form[action=?] button", faq_entry_path(@first), text: "Delete this question"
    delete faq_entry_path(@first)
    assert_redirected_to list_faq_entries_path
    assert_not FaqEntry.exists?(@first.id)
  end

  test "categories reorder, and one with questions can't be deleted" do
    sign_in
    get list_faq_categories_path
    assert_select "tbody tr", count: FaqCategory.count
    assert_no_difference("FaqCategory.count") { delete faq_category_path(@general) }
    get edit_faq_category_path(@general)
    assert_select "button", text: "Delete this category", count: 0
    other = FaqCategory.find(2)
    post down_faq_category_path(@general)
    assert_operator @general.reload.position, :>, other.reload.position
  end

  test "a highlighted question stands out on the FAQ page" do
    sign_in
    patch faq_entry_path(@second), params: { faq_entry: { highlighted: "1" } }
    assert @second.reload.highlighted
    get list_faq_entries_path
    assert_select "#faq-entry-#{@second.id} svg.faq-star"
    get "/about/help"
    assert_select "#faq a[href=?]", list_faq_entries_path, text: /Edit the FAQ/
    assert_select "details.is-highlighted[id=?]", @second.id.to_s, text: /Who runs it/
    assert_select "details.is-highlighted", count: 1
  end

  test "visitors can't change the FAQ, and Help is in the main menu" do
    post up_faq_entry_path(@second)
    assert_equal [ @first.id, @second.id ], @general.faq_entries.reload.map(&:id)
    get root_path
    assert_select ".main-nav-link[href=?]", "/about/help", text: "Help"
  end
end
