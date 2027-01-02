require "application_system_test_case"

# Buttons and links must stay whole at every common window width: no page may scroll sideways,
# and no control may stick out past the window or be clipped by a container that hides overflow. A header button cut
# on the right has come back more than once, so this walks the main pages, signed out and in,
# in both languages.
class ControlsFitSystemTest < ApplicationSystemTestCase
  WIDTHS = [ 1440, 1280, 1100, 1024, 960, 901, 900, 820, 768, 600, 390, 360 ].freeze
  PAGES = [ "/", "/campaigns", "/networks", "/facilities/list", "/conditions/listall", "/items/list", "/shelters/1",
            "/about", "/about/contact", "/about/cookies", "/user/login", "/user/signup" ].freeze
  ADMIN_PAGES = [ "/admin/list", "/admin/users", "/admin/users/new", "/admin/users/1000001/edit", "/admin/campaigns",
                  "/admin/settings/edit", "/admin/stats", "/admin/suggestions", "/admin/archive", "/admin/activity",
                  "/faq_entries/list", "/faq_entries/1/edit", "/faq_categories/list", "/about/help", "/favorites",
                  "/admin/announcements", "/admin/announcements/new" ].freeze

  # Lists a page that scrolls sideways, and controls that cross the window edge or an ancestor
  # that clips its content. Controls inside a box that scrolls sideways are reachable, map and
  # grid internals pan on purpose, and screen-reader-only text and the skip link are not shown.
  CLIPPED_CONTROLS_JS = <<~JS.freeze
    (() => {
      const width = document.documentElement.clientWidth
      const clipped = []
      const pageWidth = document.documentElement.scrollWidth
      if (pageWidth > width + 1) clipped.push(`page is ${pageWidth}px wide in a ${width}px window and scrolls sideways`)
      for (const el of document.querySelectorAll("a, button, input, select, textarea, summary, .btn")) {
        const box = el.getBoundingClientRect(), style = getComputedStyle(el)
        if (!box.width || !box.height || style.visibility === "hidden") continue
        if (el.closest(".skip-link, .visually-hidden, .leaflet-container, .ag-root-wrapper, [hidden]")) continue
        let left = 0, right = width, scrolls = false
        for (let parent = el.parentElement; parent && parent !== document.body; parent = parent.parentElement) {
          const overflow = getComputedStyle(parent).overflowX
          if (overflow === "auto" || overflow === "scroll") { scrolls = true; break }
          if (overflow === "hidden" || overflow === "clip") {
            const area = parent.getBoundingClientRect()
            left = Math.max(left, area.left); right = Math.min(right, area.right)
          }
        }
        if (scrolls || right - left <= 1) continue
        if (box.right > right + 1 || box.left < left - 1) {
          const label = (el.textContent || el.getAttribute("aria-label") || el.name || el.className).trim().replace(/\\s+/g, " ").slice(0, 40)
          clipped.push(`${label} at ${Math.round(box.left)}–${Math.round(box.right)}px, visible area ${Math.round(left)}–${Math.round(right)}px`)
        }
      }
      return clipped
    })()
  JS

  # The rich text editor loads after the page and then folds its toolbar to fit (a "..." menu).
  def wait_for_rich_editors
    return unless page.has_css?("lexxy-editor", wait: 0)
    assert_selector "lexxy-editor lexxy-toolbar", wait: 5
    evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1]
      requestAnimationFrame(() => requestAnimationFrame(() => setTimeout(done, 100)))
    JS
  end

  def assert_controls_fit(paths, who, locale)
    problems = []
    WIDTHS.each do |width|
      current_window.resize_to(width, 900)
      paths.each do |path|
        # Other languages live under their prefix (/es, /fr, /pt-br); admin pages are English only.
        visit(path.start_with?("/admin") ? path : SiteLanguage.prefixed(path, locale))
        wait_for_rich_editors
        evaluate_script(CLIPPED_CONTROLS_JS).each { |problem| problems << "#{who}, #{locale}, #{width}px, #{path}: #{problem}" }
      end
    end
    assert_empty problems, "Controls cut off at the page edge:\n#{problems.uniq.join("\n")}"
  ensure
    current_window.resize_to(1400, 1000)
  end

  # One test per language, so they can run side by side.
  SiteLanguage::ALL.each_key do |locale|
    test "controls fit the window for visitors in #{locale}" do
      # The email preferences page opened from an email's link (no sign-in).
      assert_controls_fit(PAGES + [ "/email/preferences/#{users(:bob).generate_token_for(:email_preferences)}" ], "visitor", locale)
    end

    test "controls fit the window for signed-in admins in #{locale}" do
      visit "/user/login"
      fill_in "user_login", with: "bob"
      fill_in "user_password", with: "atest"
      find("input[type=submit]").click
      assert_no_current_path "/user/login"
      # A campaign's edit page with the bulk finder showing results (bug bash 261204-003).
      campaign = Campaign.create!(name: "Fit Check Network", status: "active", network: true)
      assert_controls_fit(PAGES + ADMIN_PAGES + [ "/user/#{users(:bob).id}/edit", "/admin/campaigns/#{campaign.slug}/edit?find=test+shelter" ], "admin", locale)
    end
  end
end
