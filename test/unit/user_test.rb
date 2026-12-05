require "test_helper"

class UserTest < ActiveSupport::TestCase
  fixtures :users

  setup do
    @bob = users(:bob)
    @longbob = users(:longbob)
  end

  def test_auth
    assert_equal @bob, User.authenticate("bob", "atest")
    assert_nil User.authenticate("nonbob", "atest")
  end


  def test_passwordchange
    @longbob.change_password("nonbobpasswd")
    @longbob.save
    assert_equal @longbob, User.authenticate("longbob", "nonbobpasswd")
    assert_nil User.authenticate("longbob", "alongtest-new")
    @longbob.change_password("alongtest-new")
    @longbob.save
    assert_equal @longbob, User.authenticate("longbob", "alongtest-new")
    assert_nil User.authenticate("longbob", "nonbobpasswd")
  end

  def test_disallowed_passwords
    u = User.new(firstname: "New", lastname: "User", email: "new@test.example")
    u.login = "nonbob"

    u.change_password("tiny")
    assert !u.save
    assert u.errors[:password].any?()

    u.change_password("hugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehugehuge")
    assert !u.save
    assert u.errors[:password].any?()

    u.change_password("")
    assert !u.save
    assert u.errors[:password].any?()

    u.change_password("bobs_secure_password")
    assert u.save
    assert u.errors.empty?
  end

  def test_bad_logins
    u = User.new(firstname: "New", lastname: "User", email: "new@test.example")
    u.change_password("bobs_secure_password")

    u.login = "x"
    assert !u.save
    assert u.errors[:login].any?()

    u.login = "hugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhugebobhug"
    assert !u.save
    assert u.errors[:login].any?()

    u.login = ""
    assert !u.save
    assert u.errors[:login].any?()

    u.login = "okbob"
    assert u.save
    assert u.errors.empty?
  end


  def test_collision
    u = User.new(firstname: "New", lastname: "User", email: "new@test.example")
    u.login = "existingbob"
    u.change_password("bobs_secure_password")
    assert !u.save
  end


  def test_create
    u = User.new(firstname: "New", lastname: "User", email: "new@test.example")
    u.login = "nonexistingbob"
    u.change_password("bobs_secure_password")

    assert u.save
  end
end
