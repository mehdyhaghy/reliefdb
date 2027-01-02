require "application_system_test_case"

class FaqLinkTest < ApplicationSystemTestCase
  test "the footer's vetting link opens the answer (bug bash 270102-007)" do
    category = FaqCategory.create!(name: "General", position: 1)
    FaqEntry.where(id: FaqEntry::VETTING_ID).delete_all
    FaqEntry.create!(id: FaqEntry::VETTING_ID, title: "Do you vet these organizations?", text: "No, we only list them.", faq_category: category)
    visit "/about"
    within("footer") { click_link "We don't vet organizations" }
    assert_text "No, we only list them."
  end
end
