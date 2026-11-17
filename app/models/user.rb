class User < ApplicationRecord
  has_secure_password
  self.ignored_columns += [ "api_token" ]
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
    transaction do
      return false unless update(attributes)
      api_tokens.delete_all
      sessions.destroy_all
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
