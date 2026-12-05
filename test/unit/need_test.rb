require "test_helper"

class NeedTest < ActiveSupport::TestCase
  fixtures :conditions

  def setup
    @need = Need.find(3)
  end

  # Replace this with your real tests.
  def test_truth
    assert_kind_of Need,  @need
  end
end
