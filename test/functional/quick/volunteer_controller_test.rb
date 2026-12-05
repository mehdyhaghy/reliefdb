require "test_helper"


class Quick::VolunteerControllerTest < ActionController::TestCase
  def setup
    @controller = Quick::VolunteerController.new
    session[:user_id] = users(:bob).id
    session[:last_activity] = Time.current
    session[:credential_version] = users(:bob).credential_version
  end

  # Replace this with your real tests.
  def test_truth
    assert true
  end
end
