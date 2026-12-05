require "test_helper"

# Production loads every class at boot; development and tests load them on first use.
# A gem update that breaks a class only used in some pages (e.g. Prism 2 vs Phlex's refract)
# would pass the other tests and fail the deploy, so load everything here.
class EagerLoadTest < ActiveSupport::TestCase
  test "all application and gem code loads as it does in production" do
    assert_nothing_raised do
      Rails.application.eager_load!
      Zeitwerk::Loader.eager_load_all
    end
  end
end
