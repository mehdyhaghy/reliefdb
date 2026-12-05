require "test_helper"

class CategoryTest < ActiveSupport::TestCase
  fixtures :categories

  def setup
    @category = Category.find(1)
  end

  # Replace this with your real tests.
  def test_truth
    assert_kind_of Category,  @category
  end
end
