require "test_helper"

# "We don't vet organizations", linked to its FAQ answer (bug bash 270102-007).
class VettingLinkTest < ActionDispatch::IntegrationTest
  test "every page's footer and each facility record link to the answer" do
    [ root_path, "/facilities/list", "/conditions/listall", "/campaigns", "/about" ].each do |path|
      get path
      assert_select "footer a[href=?]", "/about/faq##{FaqEntry::VETTING_ID}", { text: "We don't vet organizations" }, path
    end
    get shelter_path(shelters(:first_shelter))
    assert_select "section[aria-labelledby=contact-heading] .not-vetted a[href=?]", "/about/faq##{FaqEntry::VETTING_ID}"
    get "/es/about"
    assert_select "footer a[href=?]", "/es/about/faq##{FaqEntry::VETTING_ID}", text: "No verificamos las organizaciones"
  end
end
