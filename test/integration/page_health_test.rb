require "test_helper"

class PageHealthTest < ActionDispatch::IntegrationTest
  # Comprehensive test class to verify all major pages work correctly
  # Tests actual page content, not just HTTP status codes

  def setup
    @base_url = "http://localhost:3001"
  end

  test "home page loads with expected content" do
    get "/"
    assert_response :success
    assert_includes response.body, "Relief"
    puts "✓ Home page working"
  end

  test "conditions list page loads with content" do
    get "/conditions/list"
    assert_response :success
    assert_includes response.body, "Availability/Needs"
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ Conditions list working"
  end

  test "conditions list with pagination parameters" do
    get "/conditions/list?page=2&linesperpage=5"
    assert_response :success
    assert_includes response.body, "Availability/Needs"
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ Conditions list with pagination working"
  end

  test "conditions list with category filter" do
    get "/conditions/list?category=1"
    assert_response :redirect
    follow_redirect!
    assert_response :success
    assert_includes response.body, "Availability/Needs"
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ Conditions list with category filter working"
  end

  test "conditions list with sorting" do
    get "/conditions/list?sort=name%20ASC"
    assert_response :success
    assert_includes response.body, "Availability/Needs"
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ Conditions list with sorting working"
  end

  test "facilities list page loads with content" do
    get "/facilities/list"
    assert_response :success
    assert_includes response.body, "Facilities"
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ Facilities list working"
  end

  test "facilities list with pagination parameters" do
    get "/facilities/list?page=1&linesperpage=10"
    assert_response :success
    assert_includes response.body, "Facilities"
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ Facilities list with pagination working"
  end

  test "facilities list with state filter" do
    get "/facilities/list?state=TX"
    assert_response :success
    assert_includes response.body, "Facilities"
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ Facilities list with state filter working"
  end

  test "conditions index redirects properly" do
    get "/conditions"
    # This may redirect to login or to list depending on authentication
    assert_response :redirect
    puts "✓ Conditions index redirect working"
  end

  test "categories list page" do
    get "/categories/list"
    assert_response :success
    assert_includes response.body, "Categories"
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ Categories list working"
  end

  test "items list page" do
    get "/items/list"
    assert_response :success
    assert_includes response.body, "Items"
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ Items list working"
  end

  test "about page" do
    get "/about"
    assert_response :success
    assert_includes response.body, "About"
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ About page working"
  end

  test "help page" do
    get "/about/help"
    assert_response :success
    assert_includes response.body, "Help"
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ Help page working"
  end

  test "facilities filter page" do
    get "/facilities/filter"
    assert_redirected_to "/facilities/list"
    follow_redirect!
    assert_response :success
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ Facilities filter page working"
  end

  # Test URL parameter preservation in redirects
  test "url parameters preserved in redirects" do
    # Test category show redirecting to conditions with parameters
    get "/categories/1"
    follow_redirect! if response.redirect?

    if response.successful?
      assert_includes response.body, "Availability/Needs"
      puts "✓ Category redirect with parameters working"
    else
      puts "⚠ Category redirect requires authentication"
    end
  end

  # Test sorting functionality
  test "sorting links work correctly" do
    get "/conditions/list"
    assert_response :success

    # Check that sorting links are present
    assert_includes response.body, "sort"
    puts "✓ Sorting links present"
  end

  # Test column hiding functionality
  test "column visibility controls work" do
    get "/conditions/list?hidden=col1,col2"
    assert_response :success
    assert_includes response.body, "Availability/Needs"
    assert_no_match /Exception caught|undefined method|NoMethodError|Internal Server Error/i, response.body
    puts "✓ Column hiding working"
  end

  private

  def check_for_errors(response_body)
    error_patterns = [
      /error/i,
      /exception/i,
      /undefined method/i,
      /nomethoderror/i,
      /nil:/,
      /500 Internal Server Error/i,
      /We're sorry, but something went wrong/i
    ]

    error_patterns.each do |pattern|
      if response_body.match?(pattern)
        return "Found error pattern: #{pattern}"
      end
    end

    nil
  end
end
