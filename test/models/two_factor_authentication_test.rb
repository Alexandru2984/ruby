require "test_helper"

class TwoFactorAuthenticationTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @session = @user.sessions.create!
    @secret = @user.begin_otp_setup!(@session.id)
  end

  def enable
    @user.enable_otp!(ROTP::TOTP.new(@secret).now, session_id: @session.id)
  end

  test "setup is encrypted bound to its user and session and expires" do
    assert_not_includes @user.otp_pending_ciphertext, @secret
    assert_equal @secret, @user.otp_setup_secret(@session.id)
    assert_nil @user.otp_setup_secret(@session.id + 1)
    other = users(:two)
    other.update!(otp_pending_ciphertext: @user.otp_pending_ciphertext, otp_pending_session_id: @session.id, otp_pending_expires_at: 10.minutes.from_now)
    assert_nil other.otp_setup_secret(@session.id)
    travel 11.minutes do
      assert_nil @user.enable_otp!(ROTP::TOTP.new(@secret).now, session_id: @session.id)
    end
    assert_not @user.reload.otp_enabled?
  end

  test "enrollment revokes access and keeps only recovery digests" do
    token = issue_api_key(@user)
    codes = enable
    assert_equal 10, codes.uniq.size
    assert @user.otp_enabled?
    assert_equal @secret, @user.otp_secret
    assert_not_includes @user.otp_secret_ciphertext, @secret
    assert_nil @user.otp_pending_ciphertext
    assert_empty @user.sessions
    assert_nil ApiToken.authenticate(token)
    assert_equal 10, @user.otp_recovery_digests.size
    codes.each { |code| assert_not_includes @user.attributes.to_s, code }
    assert_not_includes @user.inspect, @user.otp_secret_ciphertext
  end

  test "a revoked setup session cannot activate MFA" do
    @session.destroy!
    assert_nil enable
    assert_not @user.reload.otp_enabled?
  end

  test "authenticator and recovery codes cannot be replayed" do
    codes = enable
    assert_not @user.with_lock { @user.consume_second_factor(ROTP::TOTP.new(@secret).now) }
    travel 61.seconds do
      code = ROTP::TOTP.new(@secret).now
      assert @user.with_lock { @user.consume_second_factor(code) }
      assert_not @user.with_lock { @user.consume_second_factor(code) }
    end
    assert @user.with_lock { @user.consume_second_factor(codes.first) }
    assert_not @user.with_lock { @user.consume_second_factor(codes.first) }
    assert_equal 9, @user.reload.otp_recovery_digests.size
  end

  test "shared failure lock persists across new challenges" do
    codes = enable
    2.times do
      challenge, = LoginChallenge.issue!(@user, expected_password_digest: @user.password_digest)
      5.times { assert_not challenge.complete("invalid") { flunk "must not grant access" } }
      assert challenge.reload.consumed_at
    end
    assert_equal 10, @user.reload.otp_failed_attempts
    assert @user.otp_locked_until > Time.current
    fresh, = LoginChallenge.issue!(@user, expected_password_digest: @user.password_digest)
    assert_not fresh.complete(codes.first) { flunk "locked" }
    travel 11.minutes do
      fresh, = LoginChallenge.issue!(@user, expected_password_digest: @user.password_digest)
      assert fresh.complete(codes.first) { |user| assert_equal @user, user }
    end
  end

  test "challenges expire and password changes invalidate all preauthentication" do
    codes = enable
    challenge, raw = LoginChallenge.issue!(@user, expected_password_digest: @user.password_digest)
    assert_equal challenge, LoginChallenge.from_secret(raw)
    assert_not_includes challenge.attributes.to_s, raw
    travel 6.minutes do
      assert_nil LoginChallenge.from_secret(raw)
      assert_not challenge.complete(codes.first) { flunk "expired" }
    end
    @user.reset_credentials(password: "new-password", password_confirmation: "new-password")
    assert_nil LoginChallenge.from_secret(raw)
    assert @user.reload.otp_enabled?
    assert_equal @secret, @user.otp_secret
  end
end
