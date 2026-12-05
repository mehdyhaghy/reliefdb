require "test_helper"

class SurplusTest < ActiveSupport::TestCase
  fixtures :conditions

  def setup
    @surplus = Surplus.find(4)
  end

  # Replace this with your real tests.
  def test_truth
    assert_kind_of Surplus,  @surplus
  end
end
