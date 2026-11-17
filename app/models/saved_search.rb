class SavedSearch < ApplicationRecord
  FILTER_KEYS = %w[q tag filter sort].freeze
  belongs_to :user
  belongs_to :collection, optional: true
  normalizes :name, with: ->(value) { value.strip.squeeze(" ") }
  validates :name, presence: true, length: { maximum: 64 }, uniqueness: { scope: :user_id, case_sensitive: false }
  validate :valid_filters
  validate :owned_collection
  validate :account_limit, on: :create

  def query_params
    filters.slice(*FILTER_KEYS).compact_blank.merge(collection_id.present? ? { "collection_id" => collection_id } : {})
  end

  private
    def valid_filters
      unless filters.is_a?(Hash) && (filters.keys - FILTER_KEYS).empty? && filters.values.all? { |value| value.is_a?(String) }
        return errors.add(:filters, "contain unsupported values")
      end
      errors.add(:filters, "search is too long") if filters.fetch("q", "").length > 200
      errors.add(:filters, "tag is too long") if filters.fetch("tag", "").length > Tag::NAME_MAX_LENGTH
      errors.add(:filters, "unknown filter") if filters["filter"].present? && !BookmarkQuery::FILTERS.key?(filters["filter"])
      errors.add(:filters, "unknown sort") if filters["sort"].present? && !BookmarkQuery::SORTS.key?(filters["sort"])
    end

    def owned_collection
      errors.add(:collection, "must belong to your account") if (collection_id.present? && collection.nil?) || (collection && collection.user_id != user_id)
    end

    def account_limit
      errors.add(:base, "You can save up to 50 views.") if user && user.saved_searches.count >= 50
    end
end
