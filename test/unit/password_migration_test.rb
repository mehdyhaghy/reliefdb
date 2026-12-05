require "test_helper"

class PasswordMigrationTest < ActiveSupport::TestCase
  test "original SHA1 fixture upgrades without losing account relationships" do
    user = users(:bob)
    user.update_columns(salt: "7f8b036f9b647d46d22abdbfc8113f44a88f9889", salted_password: "ef94c16f6c124a4e84cc215c164767bfa25f6e92")
    user.shelters << shelters(:first_shelter)
    assert_equal user, User.authenticate("BOB", "atest")
    assert user.reload.password_digest.start_with?("$2")
    assert_nil user.salted_password
    assert_nil user.salt
    assert_equal [ shelters(:first_shelter) ], user.shelters.to_a
    assert User.authenticate("bob", "atest")
  end

  test "SHA256 upgrades only after successful verification" do
    user = users(:bob)
    assert_nil User.authenticate("bob", "incorrect")
    assert_nil user.reload.password_digest
    assert_equal user, User.authenticate("bob", "atest")
    assert_nil user.reload.salted_password
  end

  test "new passwords use bcrypt including creation blocks" do
    user = User.create!(login: "newuser", firstname: "New", lastname: "User", email: "new@example.com", verified: 1) do |record|
      record.change_password("SecurePassword123!")
    end
    assert user.password_digest.start_with?("$2")
    assert_nil user.salted_password
    assert User.authenticate("newuser", "SecurePassword123!")
    assert_nil User.authenticate("newuser", "SecurePassword123! ")
  end

  test "unverified deleted missing and malformed hashes cannot log in" do
    user = users(:bob)
    user.update_columns(verified: 0)
    assert_nil User.authenticate("bob", "atest")
    user.update_columns(verified: 1, deleted: 1)
    assert_nil User.authenticate("bob", "atest")
    user.update_columns(deleted: 0, salted_password: nil)
    assert_nil User.authenticate("bob", "atest")
    user.update_columns(password_digest: "invalid")
    assert_nil User.authenticate("bob", "atest")
    assert_nil User.authenticate("bob", nil)
  end

  test "passwords longer than 72 bytes are rejected" do
    user = users(:bob)
    user.change_password("é" * 37)
    refute user.valid?
    assert user.errors[:password].any?
  end
  test "blank password change cannot erase an existing credential" do
    user = User.authenticate("bob", "atest")
    digest = user.password_digest
    user.reload.change_password("")
    refute user.save
    assert_equal digest, user.reload.password_digest
  end
end
