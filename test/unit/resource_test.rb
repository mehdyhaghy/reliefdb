require "test_helper"

class ResourceTest < ActiveSupport::TestCase
  fixtures :resources

  def setup
    @resource = Resource.find(1)
  end

  # Replace this with your real tests.
  def test_truth
    assert_kind_of Resource,  @resource
  end
end
