require "digest"

module TwoFactorAuthentication
  extend ActiveSupport::Concern

  def otp_enabled?
    otp_enabled_at.present?
  end

  def otp_secret
    decrypt_otp(otp_secret_ciphertext, "active")
  end

  def otp_setup_secret(session_id)
    return unless otp_pending_session_id == session_id && otp_pending_expires_at && otp_pending_expires_at > Time.current
    decrypt_otp(otp_pending_ciphertext, "setup")
  end

  def begin_otp_setup!(session_id)
    with_lock do
      raise ActiveRecord::RecordInvalid, self if otp_enabled?
      secret = ROTP::Base32.random_base32(32)
      update!(otp_pending_ciphertext: encrypt_otp(secret, "setup"), otp_pending_expires_at: 10.minutes.from_now, otp_pending_session_id: session_id)
      secret
    end
  end

  def enable_otp!(code, session_id:)
    with_lock do
      secret = otp_setup_secret(session_id)
      matched = secret && ROTP::TOTP.new(secret).verify(code.to_s, drift_behind: 30, drift_ahead: 30)
      unless matched && !otp_enabled? && sessions.active.exists?(id: session_id)
        errors.add(:base, "Setup expired or verification failed. Use a fresh authenticator code.")
        next nil
      end
      codes = generate_recovery_codes
      update!(otp_secret_ciphertext: encrypt_otp(secret, "active"), otp_enabled_at: Time.current,
        otp_last_used_at: matched, otp_recovery_digests: recovery_digests(codes), security_version: security_version + 1,
        otp_pending_ciphertext: nil, otp_pending_expires_at: nil, otp_pending_session_id: nil,
        otp_failed_attempts: 0, otp_locked_until: nil, otp_failure_window_at: nil)
      revoke_security_access!
      yield if block_given?
      codes
    end
  end

  # Invalid attempts commit their shared, server-side budget. The caller raises
  # or renders after this transaction, so an exception cannot undo the budget.
  def confirm_sensitive_action(password:, code:, session_id:)
    confirmed = false
    with_lock do
      if authenticate(password.to_s) && sessions.active.exists?(id: session_id)
        if !otp_enabled? || consume_second_factor(code)
          confirmed = true
          yield if block_given?
        end
      end
    end
    confirmed
  end

  def consume_second_factor(code)
    # Called with the user row transaction held (including SQLite BEGIN IMMEDIATE).
    return false unless otp_enabled?
    now = Time.current
    return false if otp_locked_until && otp_locked_until > now
    normalized = code.to_s.delete(" -").downcase
    matched = nil
    recovery_index = nil
    if normalized.match?(/\A[0-9a-f]{24}\z/)
      digest = Digest::SHA256.hexdigest(normalized)
      recovery_index = otp_recovery_digests.index { |stored| ActiveSupport::SecurityUtils.secure_compare(stored, digest) }
    elsif normalized.match?(/\A[0-9]{6}\z/) && (secret = otp_secret)
      matched = ROTP::TOTP.new(secret).verify(normalized, drift_behind: 30, drift_ahead: 30, after: otp_last_used_at)
    end
    if matched || recovery_index
      remaining = otp_recovery_digests.dup
      remaining.delete_at(recovery_index) if recovery_index
      update!(otp_last_used_at: matched || otp_last_used_at, otp_recovery_digests: remaining,
        otp_failed_attempts: 0, otp_failure_window_at: nil, otp_locked_until: nil)
      true
    else
      attempts = otp_failure_window_at && otp_failure_window_at > 10.minutes.ago ? otp_failed_attempts + 1 : 1
      update!(otp_failed_attempts: attempts, otp_failure_window_at: attempts == 1 ? now : otp_failure_window_at,
        otp_locked_until: attempts >= 10 ? 10.minutes.from_now : nil)
      false
    end
  end

  def disable_otp!
    update!(otp_secret_ciphertext: nil, otp_enabled_at: nil, otp_last_used_at: nil, otp_recovery_digests: [],
      otp_pending_ciphertext: nil, otp_pending_expires_at: nil, otp_pending_session_id: nil,
      otp_failed_attempts: 0, otp_failure_window_at: nil, otp_locked_until: nil, security_version: security_version + 1)
    revoke_security_access!
  end

  def regenerate_recovery_codes!
    codes = generate_recovery_codes
    update!(otp_recovery_digests: recovery_digests(codes), security_version: security_version + 1)
    revoke_security_access!
    codes
  end

  private
    def revoke_security_access!
      api_tokens.delete_all
      sessions.delete_all
      login_challenges.delete_all
    end

    def generate_recovery_codes
      Array.new(10) { SecureRandom.hex(12).scan(/.{4}/).join("-") }
    end

    def recovery_digests(codes)
      codes.map { |code| Digest::SHA256.hexdigest(code.delete("-")) }
    end

    def otp_encryptor
      key = Rails.application.key_generator.generate_key("bookmarks/totp/v1", 32)
      ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-gcm", serializer: JSON)
    end

    def encrypt_otp(secret, purpose)
      otp_encryptor.encrypt_and_sign(secret, purpose: "#{purpose}/#{id}")
    end

    def decrypt_otp(ciphertext, purpose)
      otp_encryptor.decrypt_and_verify(ciphertext, purpose: "#{purpose}/#{id}") if ciphertext
    rescue ActiveSupport::MessageEncryptor::InvalidMessage
      nil
    end
end
