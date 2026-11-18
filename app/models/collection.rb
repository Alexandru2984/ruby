class Collection < ApplicationRecord
  belongs_to :user
  has_many :bookmarks, dependent: :nullify
  has_many :saved_searches, dependent: :nullify
  normalizes :name, with: ->(value) { value.strip.squeeze(" ") }
  validates :name, presence: true, length: { maximum: 64 }, uniqueness: { scope: :user_id, case_sensitive: false }
  validates :description, length: { maximum: 500 }
  validate :account_limit, on: :create
  scope :alphabetical, -> { order(Arel.sql("name COLLATE NOCASE")) }

  def shared? = share_token.present?

  # Every call issues a new secret link; the previous one stops working.
  def share!
    update!(share_token: self.class.generate_unique_secure_token(length: 32), shared_at: Time.current)
  end

  def unshare!
    update!(share_token: nil, shared_at: nil)
  end

  # What a visitor of the secret link sees: never archived links or notes.
  def public_bookmarks
    bookmarks.active.includes(:tags).newest_first
  end

  private
    def account_limit
      errors.add(:base, "You can create up to 100 collections.") if user && user.collections.count >= 100
    end
end
