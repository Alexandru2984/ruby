class User < ApplicationRecord
  has_secure_password
  include TwoFactorAuthentication
  self.filter_attributes += %i[otp_secret_ciphertext otp_pending_ciphertext otp_recovery_digests]
  self.ignored_columns += [ "api_token" ]
  has_many :login_challenges, dependent: :destroy
  has_many :api_tokens, dependent: :destroy
  has_many :saved_searches, dependent: :destroy
  has_many :collections, dependent: :destroy
  has_many :sessions, dependent: :destroy
  has_many :bookmarks, dependent: :destroy
  has_many :tags, dependent: :destroy

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  validates :email_address, presence: true,
                            uniqueness: { case_sensitive: false },
                            format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :password, length: { minimum: 8, maximum: 72 }, allow_nil: true

  def reset_credentials(attributes)
    with_lock do
      return false unless update(attributes.merge(security_version: security_version + 1))
      api_tokens.delete_all
      sessions.destroy_all
      login_challenges.delete_all
    end
    true
  end

  # Public sharing is opt-in: no token means nothing is exposed.
  def sharing_enabled?
    public_token.present?
  end

  def enable_public_sharing!
    update!(public_token: self.class.generate_unique_secure_token)
  end

  def disable_public_sharing!
    update!(public_token: nil)
  end
end
