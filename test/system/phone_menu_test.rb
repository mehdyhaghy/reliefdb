require "application_system_test_case"

# On phones the main links are in the menu, so the page starts higher (bug bash 261016-04).
class PhoneMenuTest < ApplicationSystemTestCase
  setup { current_window.resize_to(360, 800) }
  teardown { current_window.resize_to(1400, 1000) }

  def open_menu
    assert_no_selector "#header .main-nav-link"
    find("#header summary.menu-button").click
    within("#header details[open] .phone-links") do
      assert_selector "a", count: 7
      left, right = evaluate_script("(() => { const r = document.querySelector('#header details[open] .top-nav').getBoundingClientRect(); return [r.left, r.right] })()")
      assert_operator left, :>=, 0
      assert_operator right, :<=, 360
    end
  end

  test "visitors reach the main pages from the menu; wider windows keep the row of links" do
    visit "/"
    open_menu
    within("#header details[open]") do
      assert_link "Donate!"
      click_link "Campaigns"
    end
    assert_current_path "/campaigns"
    find("#header summary.menu-button").click
    assert_selector "#header .phone-links a[aria-current=page]", text: "Campaigns"
    current_window.resize_to(1280, 900)
    assert_selector "#header .main-nav-link", count: 7
    assert_no_selector "#header .phone-links"
  end

  test "signed in, the menu button sits beside the account picture" do
    visit "/user/login"
    fill_in "user_login", with: "bob"
    fill_in "user_password", with: "atest"
    find("input[type=submit]").click
    assert_no_current_path "/user/login"
    open_menu
    find("#header summary.avatar").click
    assert_no_selector "#header .phone-links"
    assert_selector "#header .account-menu .btn-logout"
    current_window.resize_to(1280, 900)
    assert_no_selector "#header .phone-menu"
  end

  test "the notice's text and close button share the row" do
    SiteSetting.instance.update!(banner_enabled: true, banner_message: "Welcome to the Relief Database! Find help! Find ways to help!")
    visit "/"
    notice, close = evaluate_script("['.announcement', '.announcement-dismiss'].map(q => { const r = document.querySelector(q).getBoundingClientRect(); return [r.top, r.bottom] })")
    assert_operator close[1], :<=, notice[1] + 1
    assert_operator notice[1] - notice[0], :<, 110
    find(".announcement-dismiss").click
    assert_no_selector ".announcement"
  end
end
