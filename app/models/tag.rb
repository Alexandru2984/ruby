class Tag < ApplicationRecord
  NAME_MAX_LENGTH = 40

  belongs_to :user
  has_many :taggings, dependent: :destroy
  has_many :bookmarks, through: :taggings

  normalizes :name, with: ->(name) { name.strip.downcase.squeeze(" ") }

  validates :name, presence: true,
                   length: { maximum: NAME_MAX_LENGTH },
                   uniqueness: { scope: :user_id }

  scope :alphabetical, -> { order(:name) }

  def rename_or_merge!(value)
    normalized = self.class.normalize_value_for(:name, value.to_s)
    user.with_lock do
      reload
      old_name = name
      unless normalized.present? && normalized.length <= NAME_MAX_LENGTH
        self.name = normalized
        valid?
        raise ActiveRecord::RecordInvalid, self
      end
      target = user.tags.find_by(name: normalized)
      if target && target.id != id
        taggings.in_batches(of: 500) do |batch|
          now = Time.current
          rows = batch.pluck(:bookmark_id).map { |bookmark_id| { bookmark_id: bookmark_id, tag_id: target.id, created_at: now, updated_at: now } }
          Tagging.insert_all(rows, unique_by: [ :bookmark_id, :tag_id ])
        end
        taggings.delete_all
        destroy!
      else
        update!(name: normalized)
      end
      user.saved_searches.find_each do |view|
        if self.class.normalize_value_for(:name, view.filters.fetch("tag", "")) == old_name
          view.update!(filters: view.filters.merge("tag" => normalized))
        end
      end
    end
  end

  # Removes tags that no longer label any bookmark.
  def self.prune_orphaned(user)
    user.tags.where.missing(:taggings).delete_all
  end
end
