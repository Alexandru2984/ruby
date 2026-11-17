require "digest"

class LoginChallenge < ApplicationRecord
  belongs_to :user
  self.filter_attributes += [ :token_digest ]
  scope :active, -> { where(consumed_at: nil).where("expires_at > ?", Time.current) }

  def self.issue!(user, expected_password_digest:)
    user.with_lock do
      unless user.otp_enabled? && ActiveSupport::SecurityUtils.secure_compare(user.password_digest, expected_password_digest)
        raise ActiveRecord::RecordNotFound
      end
      user.login_challenges.where("expires_at <= ? OR consumed_at IS NOT NULL", Time.current).delete_all
      while user.login_challenges.active.count >= 5
        user.login_challenges.active.order(:id).first.destroy!
      end
      raw = SecureRandom.urlsafe_base64(32)
      challenge = user.login_challenges.create!(token_digest: Digest::SHA256.hexdigest(raw), security_version: user.security_version, expires_at: 5.minutes.from_now)
      [ challenge, raw ]
    end
  end

  def self.from_secret(raw)
    return unless raw.is_a?(String) && raw.match?(/\A[A-Za-z0-9_-]{43}\z/)
    active.includes(:user).find_by(token_digest: Digest::SHA256.hexdigest(raw))
  end

  def complete(code)
    valid = false
    user.with_lock do
      reload
      if consumed_at.nil? && expires_at > Time.current && attempts < 5 && user.otp_enabled? && security_version == user.security_version
        if user.consume_second_factor(code)
          update!(consumed_at: Time.current)
          yield user
          valid = true
        else
          update!(attempts: attempts + 1, consumed_at: attempts + 1 >= 5 ? Time.current : nil)
        end
      end
    end
    valid
  end
end
