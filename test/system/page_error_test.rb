require "application_system_test_case"

class PageErrorTest < ApplicationSystemTestCase
  test "public navigation renders with metadata and no exception pages" do
    %w[/ /about /about/contact /about/help /about/faq /user/login /user/signup /user/forgot_password /facilities/list /facilities/filter /conditions/listall /conditions/filter /items/list /quick/start].each do |path|
      visit path
      assert_selector "title", visible: false
      assert_selector "meta[name=description]", visible: false
      assert_no_text "Exception caught"
      assert_no_text "Internal Server Error"
    end
  end

  test "help and filters accept navigation parameters" do
    %w[/about/help?id=conditions /about/help?id=facilities /about/help?id=search /about/help?helpreturn=facilities&id=search /facilities/filter?state=All /conditions/filter?state=All].each do |path|
      visit path
      assert_no_text "Exception caught"
      assert_no_text "undefined method"
      assert_selector "body"
    end
  end

  # The list is an AG Grid that sorts on the server: clicking Name twice sorts Z to A.
  test "server sorting keeps each row linked to the right facility" do
    visit "/facilities/list"
    header = find(".ag-header-cell[col-id='shelters.name'] .ag-header-cell-label")
    header.click
    assert_selector ".ag-header-cell[col-id='shelters.name'][aria-sort='ascending']"
    header.click
    assert_selector ".ag-header-cell[col-id='shelters.name'][aria-sort='descending']"
    link = find(".ag-row[row-index='0'] [col-id='shelters.name'] a", text: shelters(:another_shelter).name)
    assert_equal shelters(:another_shelter).name, link.text
    link.click
    assert_current_path shelter_path(shelters(:another_shelter))
    assert_text shelters(:another_shelter).name
  end

  test "legacy user signs in through the real browser and edits their profile" do
    visit login_user_index_path
    find('[name="user[login]"]').set("bob")
    find('[name="user[password]"]').set("atest")
    find('input[type="submit"]').click
    assert_current_path "/facilities/list"
    find("summary.avatar").click
    assert_selector 'a[href*="logout"]'
    # Let the list finish loading before leaving it, so the next page's form is not replaced under the test.
    assert_selector ".results-grid .ag-row"
    visit edit_user_path(users(:bob))
    assert_current_path edit_user_path(users(:bob))
    find('[name="user[firstname]"]').set("Robert")
    find('input[type="submit"]').click
    assert_text "Changes saved."
    assert users(:bob).reload.password_digest.present?
  end
end
