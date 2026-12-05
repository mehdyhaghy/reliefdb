require "test_helper"

# "Know an organization we're missing?" on the Contact page, reviewed in Admin › Suggestions (bug bash 261011-74).
class OrgSuggestionsTest < ActionDispatch::IntegrationTest
  def stamp(at = 1.minute.ago, sum: 7) = Rails.application.message_verifier(:org_suggestion_form).generate({ "time" => at.to_i, "sum" => sum }, expires_in: 1.day)

  def suggest(stamp: self.stamp, answer: "7", **fields)
    post suggest_about_index_path, params: { stamp:, answer:, org_suggestion: { name: "Harbor Pantry", place: "Boston, MA", website: "harborpantry.org", details: "Food on Tuesdays" }.merge(fields) }
  end

  test "the Contact page has the form, and a suggestion is saved for admins" do
    get contact_about_index_path
    assert_response :success
    assert_select "#suggest form input[name='org_suggestion[name]'][required]"
    assert_select "#suggest label[for=answer]", text: /What is \d \+ \d\?/
    assert_difference("OrgSuggestion.count", 1) { suggest }
    assert_redirected_to contact_about_index_path(anchor: "suggest")
    assert_equal "new", OrgSuggestion.last.status
    assert_difference("OrgSuggestion.count", 0) { suggest(name: "") }
    assert_response :unprocessable_entity
    assert_select ".form-errors"
    assert_difference("OrgSuggestion.count", 0) { suggest(answer: "8") }
    assert_response :unprocessable_entity
    assert_select ".form-errors li", text: /answer to the sum/
    assert_select "input[name='org_suggestion[name]'][value='Harbor Pantry']"
  end

  test "bots are thanked but nothing is saved" do
    assert_no_difference("OrgSuggestion.count") do
      post suggest_about_index_path, params: { stamp:, nickname: "bot", org_suggestion: { name: "Spam" } }
      suggest(stamp: stamp(Time.current))
      suggest(stamp: "forged")
      suggest(details: "https://a.example https://b.example https://c.example https://d.example")
    end
  end

  test "admins review suggestions; others cannot see them" do
    suggestion = OrgSuggestion.create!(name: "Harbor Pantry", place: "Boston, MA", contact: "me@example.org")
    get admin_suggestions_path
    assert_response :redirect
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get list_admin_index_path
    assert_select "a[href='#{admin_suggestions_path}']"
    get admin_suggestions_path
    assert_select "td", text: /Harbor Pantry/
    assert_select "td", text: "me@example.org"
    patch admin_suggestion_path(suggestion), params: { status: "done", return_status: "new" }
    assert_equal "done", suggestion.reload.status
    get admin_suggestions_path
    assert_select "td", text: /Harbor Pantry/, count: 0
    delete admin_suggestion_path(suggestion)
    assert_not OrgSuggestion.exists?(suggestion.id)
  end

  test "New facility from a suggestion starts filled in and closes the suggestion" do
    suggestion = OrgSuggestion.create!(name: "Harbor Pantry", place: "Boston, MA", website: "harborpantry.org", details: "Food on Tuesdays")
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    get new_shelter_path(suggestion: suggestion.id)
    assert_select "input[name='shelter[name]'][value='Harbor Pantry']"
    assert_select "input[name='shelter[town]'][value='Boston']"
    assert_select "textarea[name='shelter[info_source]']", text: /member of the public/
    assert_select "input[name=suggestion_id][value='#{suggestion.id}']"
    post shelters_path, params: { suggestion_id: suggestion.id, shelter: { name: "Harbor Pantry", town: "Boston", state: "MA", country: "US", facility_type: 2, status: 1 } }
    assert_equal "done", suggestion.reload.status
  end

  test "the Contact page takes feedback too, read by admins under Feedback" do
    get contact_about_index_path
    assert_select "#feedback form textarea[name='feedback[details]'][required]"
    assert_select "#feedback label[for=feedback-answer]", text: /What is \d \+ \d\?/
    assert_difference("OrgSuggestion.where(kind: 'feedback').count", 1) do
      post feedback_about_index_path, params: { stamp:, answer: "7", feedback: { details: "The map is great", contact: "me@example.org" } }
    end
    assert_redirected_to contact_about_index_path(anchor: "feedback")
    assert_no_difference("OrgSuggestion.count") { post feedback_about_index_path, params: { stamp:, answer: "7", feedback: { details: "" } } }
    assert_response :unprocessable_entity
    assert_select "#feedback .form-errors"
    assert_select "#suggest .form-errors", count: 0
    post login_user_index_path, params: { user: { login: "bob", password: "atest" } }
    OrgSuggestion.create!(name: "Harbor Pantry")
    get admin_suggestions_path
    assert_select "td", text: /Harbor Pantry/
    assert_select "td", text: /The map is great/, count: 0
    get admin_suggestions_path(kind: "feedback")
    assert_select "td", text: /The map is great/
    assert_select "a", text: "Add as a facility", count: 0
    message = OrgSuggestion.find_by(kind: "feedback")
    patch admin_suggestion_path(message), params: { status: "done", return_status: "new" }
    assert_redirected_to admin_suggestions_path(kind: "feedback", status: "new")
    get new_shelter_path(suggestion: message.id)
    assert_select "input[name=suggestion_id]", count: 0
  end
end
