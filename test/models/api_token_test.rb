require "test_helper"

class ApiTokenTest < ActiveSupport::TestCase
  test "only a digest and four-character hint persist and registration does not issue a key" do
    user = users(:one)
    assert_empty user.api_tokens
    key, raw = ApiToken.issue!(user: user, name: " Reader ")
    assert_equal "Reader", key.name
    assert_equal "read", key.access
    assert_match(/\Abm_[A-Za-z0-9_-]{43}\z/, raw)
    assert_equal Digest::SHA256.hexdigest(raw), key.reload.token_digest
    assert_equal raw.last(4), key.last_four
    assert_not_includes key.attributes.values, raw
    assert_not user.attributes.key?("api_token")
    assert_equal key, ApiToken.authenticate(raw)
    assert_nil ApiToken.authenticate(key.token_digest)
    assert_nil ApiToken.authenticate("")
    assert_nil ApiToken.authenticate("a" * 1000)
  end

  test "new accounts opt into API access" do
    user = User.create!(email_address: "api-opt-in@example.test", password: "secure-password")
    assert_empty user.api_tokens
  end

  test "expired credentials are refused at the expiration boundary" do
    key, raw = ApiToken.issue!(user: users(:one), name: "Expiring", lifetime: "30")
    key.reload
    travel_to(key.expires_at - 1.second, with_usec: true) { assert ApiToken.authenticate(raw) }
    travel_to(key.expires_at, with_usec: true) { assert_nil ApiToken.authenticate(raw) }
  end

  test "invalid access and lifetime fail closed" do
    assert_no_difference("ApiToken.count") do
      assert_raises(ActiveRecord::RecordInvalid) { ApiToken.issue!(user: users(:one), name: "Bad", access: "admin") }
      assert_raises(ActiveRecord::RecordInvalid) { ApiToken.issue!(user: users(:one), name: "Bad", lifetime: "-10") }
    end
  end

  test "rotation invalidates the old key and preserves access and expiration" do
    key, old = ApiToken.issue!(user: users(:one), name: "Extension", access: "read_write", lifetime: "30")
    expiry = key.expires_at
    fresh = key.rotate!
    assert_nil ApiToken.authenticate(old)
    assert_equal key, ApiToken.authenticate(fresh)
    assert_equal expiry, key.reload.expires_at
    assert key.write_access?
    assert key.rotated_at
    assert_nil key.last_used_at
  end

  test "expired keys cannot be rotated back into service" do
    key, = ApiToken.issue!(user: users(:one), name: "Expired")
    key.update!(expires_at: 1.second.ago)
    assert_raises(ActiveRecord::RecordInvalid) { key.rotate! }
  end

  test "revoking one key leaves another integration working" do
    one, raw_one = ApiToken.issue!(user: users(:one), name: "One")
    two, raw_two = ApiToken.issue!(user: users(:one), name: "Two")
    one.destroy!
    assert_nil ApiToken.authenticate(raw_one)
    assert_equal two, ApiToken.authenticate(raw_two)
  end

  test "last used writes are limited to once per fifteen minutes" do
    key, = ApiToken.issue!(user: users(:one), name: "Reader")
    key.record_use!
    first = key.reload.last_used_at
    travel 1.minute do
      key.record_use!
      assert_equal first, key.reload.last_used_at
    end
    travel 16.minutes do
      key.record_use!
      assert_operator key.reload.last_used_at, :>, first
    end
  end

  test "active key count is bounded and expired keys do not consume the limit" do
    user = users(:one)
    ApiToken::MAX_ACTIVE.times { |i| ApiToken.issue!(user: user, name: "Integration #{i}") }
    assert_raises(ActiveRecord::RecordInvalid) { ApiToken.issue!(user: user, name: "Too many") }
    user.api_tokens.first.update!(expires_at: 1.day.ago)
    assert_difference("ApiToken.count", 1) { ApiToken.issue!(user: user, name: "Replacement") }
  end

  test "password reset revokes every credential and keeps other accounts untouched" do
    user = users(:one)
    first = issue_api_key(user)
    second = issue_api_key(user)
    other = issue_api_key(users(:two))
    assert user.reset_credentials(password: "replacement-pass", password_confirmation: "replacement-pass")
    assert_nil ApiToken.authenticate(first)
    assert_nil ApiToken.authenticate(second)
    assert ApiToken.authenticate(other)
  end
end
