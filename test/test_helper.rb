ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :categories, :conditions, :faq_categories, :faq_entries, :histories, :items, :resources, :shelters, :users

    # Settings kept in process memory must not carry from one test to the next.
    setup { ProcessCache.clear }

    # Add more helper methods to be used by all tests here...
  end
end
