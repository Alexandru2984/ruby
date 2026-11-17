class Collection < ApplicationRecord
  belongs_to :user
  has_many :bookmarks, dependent: :nullify
  has_many :saved_searches, dependent: :nullify
  normalizes :name, with: ->(value) { value.strip.squeeze(" ") }
  validates :name, presence: true, length: { maximum: 64 }, uniqueness: { scope: :user_id, case_sensitive: false }
  validates :description, length: { maximum: 500 }
  validate :account_limit, on: :create
  scope :alphabetical, -> { order(Arel.sql("name COLLATE NOCASE")) }

  private
    def account_limit
      errors.add(:base, "You can create up to 100 collections.") if user && user.collections.count >= 100
    end
end
