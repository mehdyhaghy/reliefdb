require "test_helper"

class LegacyLinksTest < ActionDispatch::IntegrationTest
  test "Rails 1 show paths redirect to current pages" do
    get "/items/show/42"
    assert_redirected_to "/items/42"
    assert_response :moved_permanently
  end

  test "site links follow PUBLIC_SITE_URL" do
    ENV["PUBLIC_SITE_URL"] = "https://relief.example.org"
    shelter = Shelter.first
    shelter.update_columns(notes: "More at http://www.citizencommandcenter.org/shelters/show/#{shelter.id}")
    get "/shelters/#{shelter.id}"
    assert_includes response.body, "https://relief.example.org/shelters/#{shelter.id}"
    assert_not_includes response.body, "citizencommandcenter.org/shelters"
  ensure
    ENV.delete("PUBLIC_SITE_URL")
  end
end
