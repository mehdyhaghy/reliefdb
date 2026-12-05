require "test_helper"

# Does not load the legacy fixtures: this checks encrypted session compatibility.
class SessionSerializationTest < Minitest::Test
  def test_encrypted_cookie_metadata_round_trip
    encryptor = ActiveSupport::MessageEncryptor.new(
      SecureRandom.random_bytes(32), cipher: "aes-256-gcm", serializer: :json
    )
    session = { "user_id" => 7, "last_activity" => Time.current.iso8601 }
    cookie = encryptor.encrypt_and_sign(session, purpose: :cookie, expires_in: 60)

    assert_equal session, encryptor.decrypt_and_verify(cookie, purpose: :cookie)
    assert_nil encryptor.decrypt_and_verify(cookie, purpose: :other)
  end
end
