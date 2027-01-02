import { Application } from "@hotwired/stimulus"
import "webmcp_tools"
import "data_grid"
import "toast"
import CollapsibleController from "controllers/ruby_ui/collapsible_controller"
import AddressCheckController from "controllers/address_check_controller"
import AnnouncementController from "controllers/announcement_controller"
import AutoSubmitController from "controllers/auto_submit_controller"
import CategoryGroupsController from "controllers/category_groups_controller"
import ChecklistFilterController from "controllers/checklist_filter_controller"
import CheckAllController from "controllers/check_all_controller"
import AudienceCountController from "controllers/audience_count_controller"
import ConfirmController from "controllers/confirm_controller"
import CountryFieldsController from "controllers/country_fields_controller"
import EmailRevealController from "controllers/email_reveal_controller"
import FacilityColorsController from "controllers/facility_colors_controller"
import FacilityMapController from "controllers/facility_map_controller"
import FoldController from "controllers/fold_controller"
import ItemFilterController from "controllers/item_filter_controller"
import ItemPickerController from "controllers/item_picker_controller"
import LocationFillController from "controllers/location_fill_controller"
import LocationMapController from "controllers/location_map_controller"
import MapLookupController from "controllers/map_lookup_controller"
import MatchesMapController from "controllers/matches_map_controller"
import ListMapController from "controllers/list_map_controller"
import PasswordVisibilityController from "controllers/password_visibility_controller"
import QuickEditController from "controllers/quick_edit_controller"
import ResourcePickerController from "controllers/resource_picker_controller"
import RichEditorController from "controllers/rich_editor_controller"
import SuggestionsBannerController from "controllers/suggestions_banner_controller"
import ThemePreviewController from "controllers/theme_preview_controller"
const application = Application.start()
application.register("ruby-ui--collapsible", CollapsibleController)
application.register("address-check", AddressCheckController)
application.register("announcement", AnnouncementController)
application.register("auto-submit", AutoSubmitController)
application.register("category-groups", CategoryGroupsController)
application.register("checklist-filter", ChecklistFilterController)
application.register("check-all", CheckAllController)
application.register("audience-count", AudienceCountController)
application.register("confirm", ConfirmController)
application.register("country-fields", CountryFieldsController)
application.register("email-reveal", EmailRevealController)
application.register("facility-colors", FacilityColorsController)
application.register("facility-map", FacilityMapController)
application.register("fold", FoldController)
application.register("item-filter", ItemFilterController)
application.register("item-picker", ItemPickerController)
application.register("list-map", ListMapController)
application.register("location-fill", LocationFillController)
application.register("location-map", LocationMapController)
application.register("map-lookup", MapLookupController)
application.register("matches-map", MatchesMapController)
application.register("password-visibility", PasswordVisibilityController)
application.register("quick-edit", QuickEditController)
application.register("resource-picker", ResourcePickerController)
application.register("rich-editor", RichEditorController)
application.register("suggestions-banner", SuggestionsBannerController)
application.register("theme-preview", ThemePreviewController)

// Header menus (account avatar, guest menu) close on an outside click or Escape.
document.addEventListener("click", (event) => {
  document.querySelectorAll("details.header-menu[open]").forEach((menu) => { if (!menu.contains(event.target)) menu.open = false })
})
document.addEventListener("keydown", (event) => {
  if (event.key !== "Escape") return
  document.querySelectorAll("details.header-menu[open]").forEach((menu) => { menu.open = false; menu.querySelector("summary")?.focus() })
})

// Forms marked data-submit-once send one request: a double click (or Enter twice) is ignored
// and the buttons are disabled while the next page loads. Going Back re-enables them.
document.addEventListener("submit", (event) => {
  const form = event.target
  if (!(form instanceof HTMLFormElement) || !form.matches("[data-submit-once]")) return
  if (form.dataset.submitting) { event.preventDefault(); return }
  form.dataset.submitting = "true"
  // After this tick, so the browser has already read the clicked button's name and value.
  setTimeout(() => form.querySelectorAll("button, input[type=submit]").forEach((button) => { button.disabled = true }), 0)
})
window.addEventListener("pageshow", () => {
  document.querySelectorAll("form[data-submit-once][data-submitting]").forEach((form) => {
    delete form.dataset.submitting
    form.querySelectorAll("button, input[type=submit]").forEach((button) => { button.disabled = false })
  })
})

// Clearing a search box with its "x" shows everything again: a search the page was loaded with is
// sent again empty, as the Clear button does (bug bash 261209-006). Boxes that filter in the page
// already update on the input event the "x" fires. Enter submits by itself, so it is left alone.
document.addEventListener('submit', event => { event.target.dataset.submitted = 'true'; }, true);
window.addEventListener('pageshow', () => document.querySelectorAll('form[data-submitted]').forEach(form => { delete form.dataset.submitted; }));
document.addEventListener('search', event => {
  const input = event.target;
  if (!(input instanceof HTMLInputElement) || input.value !== '' || !input.defaultValue || !input.name || !input.form) return;
  setTimeout(() => { if (input.form.dataset.submitted !== 'true') input.form.requestSubmit(); });
}, true);


// A link to an FAQ answer ("/about/faq#20") opens it, not just scrolls to the folded question (bug bash 270102-007).
function openLinkedAnswer() {
  const answer = document.getElementById(location.hash.slice(1))
  if (answer?.tagName !== "DETAILS") return
  answer.open = true
  answer.scrollIntoView()
}
window.addEventListener("hashchange", openLinkedAnswer)
openLinkedAnswer()
