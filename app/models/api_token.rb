require "digest"

class ApiToken < ApplicationRecord
  MAX_ACTIVE = 20
  ACCESS_LEVELS = { "read" => "Read only", "read_write" => "Read and write" }.freeze
  LIFETIMES = { "30" => 30, "90" => 90, "365" => 365, "never" => nil }.freeze

  belongs_to :user
  normalizes :name, with: ->(name) { name.strip }
  validates :name, presence: true, length: { maximum: 64 }
  validates :access, inclusion: { in: ACCESS_LEVELS.keys }
  validates :token_digest, format: { with: /\A[0-9a-f]{64}\z/ }, uniqueness: true
  validates :last_four, length: { is: 4 }
  validate :active_limit, on: :create
  self.filter_attributes += [ :token_digest ]

  scope :active, -> { where("expires_at IS NULL OR expires_at > ?", Time.current) }

  def self.issue!(user:, name:, access: "read", lifetime: "90")
    token = new(user: user, name: name, access: access)
    unless LIFETIMES.key?(lifetime)
      token.errors.add(:base, "Choose a valid expiration period.")
      raise ActiveRecord::RecordInvalid, token
    end
    days = LIFETIMES.fetch(lifetime)
    token.expires_at = days.days.from_now if days
    raw = token.assign_new_secret
    user.with_lock { token.save! }
    [ token, raw ]
  end

  def self.authenticate(raw)
    return unless raw.is_a?(String) && raw.match?(/\A[A-Za-z0-9_-]{24,128}\z/)

    active.includes(:user).find_by(token_digest: Digest::SHA256.hexdigest(raw))
  end

  def rotate!
    with_lock do
      if expired?
        errors.add(:base, "This key has expired. Create a new key with a new expiration period.")
        raise ActiveRecord::RecordInvalid, self
      end
      raw = assign_new_secret
      self.rotated_at = Time.current
      self.last_used_at = nil
      self.legacy = false
      save!
      raw
    end
  end

  def assign_new_secret
    raw = "bm_#{SecureRandom.urlsafe_base64(32)}"
    self.token_digest = Digest::SHA256.hexdigest(raw)
    self.last_four = raw.last(4)
    raw
  end

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  def write_access?
    access == "read_write"
  end

  def record_use!
    self.class.where(id: id).where("last_used_at IS NULL OR last_used_at < ?", 15.minutes.ago)
        .update_all(last_used_at: Time.current)
  end

  private
    def active_limit
      errors.add(:base, "Revoke an unused key first (#{MAX_ACTIVE} active keys maximum).") if user && user.api_tokens.active.count >= MAX_ACTIVE
    end
end
