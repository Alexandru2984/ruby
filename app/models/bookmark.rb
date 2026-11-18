class Bookmark < ApplicationRecord
  MAX_TAGS = 20
  DEFAULT_ACCOUNT_LIMIT = 10_000

  # Per-account cap: every saved link triggers outbound metadata fetches and
  # daily link checks, so an open sign-up must not mean unbounded requests.
  def self.account_limit
    Integer(ENV.fetch("MAX_BOOKMARKS_PER_USER", DEFAULT_ACCOUNT_LIMIT))
  end

  # Set by restores whose entries already carry a title, so restoring a large
  # backup does not send a metadata request to every saved site.
  attr_accessor :skip_metadata_fetch
  # Imports pass one Hash for the whole run so each tag is looked up once.
  attr_writer :tag_cache

  belongs_to :user
  belongs_to :collection, optional: true
  has_many :taggings, dependent: :destroy
  has_many :tags, through: :taggings

  normalizes :url, with: ->(url) {
    url = url.strip

    begin
      url = "https://#{url}" if url.present? && URI.parse(url).scheme.nil?

      uri = URI.parse(url)
      uri.scheme = uri.scheme&.downcase
      uri.host = uri.host&.downcase
      uri.to_s
    rescue URI::InvalidURIError
      url
    end
  }

  validates :url, presence: true, length: { maximum: 2048 },
                  uniqueness: { scope: :user_id, message: "has already been bookmarked" }
  validates :title, length: { maximum: 255 }
  validates :description, length: { maximum: 2000 }
  validates :notes, length: { maximum: 10_000 }
  validate :url_must_be_http
  validate :tag_list_within_limits
  validate :owned_collection
  validate :within_account_limit, on: :create

  before_save :apply_tag_list
  after_commit -> { Tag.prune_orphaned(user) }, on: %i[ update destroy ]
  after_create_commit :fetch_metadata_later

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :tagged_with, ->(name) { joins(:tags).where(tags: { name: Tag.normalize_value_for(:name, name.to_s) }) }
  scope :favorites, -> { where(favorite: true) }
  scope :active, -> { where(archived_at: nil) }
  scope :archived, -> { where.not(archived_at: nil) }
  scope :broken, -> { where(link_status: "broken") }
  scope :unread, -> { where(read_at: nil) }
  scope :read, -> { where.not(read_at: nil) }

  SORTS = %w[newest oldest title most_visited recently_visited].freeze

  # "Remind me later": a snoozed link leaves the reading list until it is due,
  # then comes back on its own. Durations, not clock times, so there is no
  # time zone to get wrong.
  SNOOZE_CHOICES = {
    "1d" => [ "Tomorrow", 1.day ],
    "3d" => [ "In 3 days", 3.days ],
    "1w" => [ "Next week", 1.week ],
    "1m" => [ "Next month", 1.month ]
  }.freeze
  MAX_SNOOZE = 1.year

  scope :snoozed, -> { where(arel_table[:snoozed_until].gt(Time.current)) }
  scope :awake, -> { where(arel_table[:snoozed_until].eq(nil).or(arel_table[:snoozed_until].lteq(Time.current))) }
  scope :back_from_snooze, -> { where(arel_table[:snoozed_until].lteq(Time.current)) }

  # Case-insensitive substring match across title, url and description.
  def self.search(query)
    q = "%#{sanitize_sql_like(query.to_s.strip)}%"
    where(<<~SQL.squish, q: q)
      bookmarks.title LIKE :q ESCAPE '\\' OR bookmarks.url LIKE :q ESCAPE '\\'
      OR bookmarks.description LIKE :q ESCAPE '\\' OR bookmarks.notes LIKE :q ESCAPE '\\'
      OR EXISTS (SELECT 1 FROM taggings INNER JOIN tags ON tags.id = taggings.tag_id
                 WHERE taggings.bookmark_id = bookmarks.id AND tags.name LIKE :q ESCAPE '\\')
    SQL
  end

  def self.sorted_by(key)
    case key
    when "oldest"       then order(created_at: :asc, id: :asc)
    when "title"        then order(Arel.sql("title COLLATE NOCASE ASC"), id: :asc)
    when "most_visited" then order(visits_count: :desc, id: :desc)
    when "recently_visited" then order(last_visited_at: :desc, id: :desc)
    else newest_first
    end
  end

  def archived?
    archived_at.present?
  end

  def read?
    read_at.present?
  end

  def link_broken?
    link_status == "broken"
  end

  def snoozed?
    snoozed_until&.future? || false
  end

  def back_from_snooze?
    snoozed_until.present? && !snoozed?
  end

  def snooze!(choice)
    _label, duration = SNOOZE_CHOICES.fetch(choice)
    update!(snoozed_until: duration.from_now)
  end

  def archive!
    update!(archived_at: Time.current, snoozed_until: nil)
  end

  def unarchive!
    update!(archived_at: nil)
  end

  # Counts a click-through without bumping updated_at; atomic in SQL so
  # concurrent visits don't lose increments.
  def register_visit!
    self.class.where(id: id).update_all([ "visits_count = visits_count + 1, last_visited_at = ?", Time.current ])
  end

  # Comma-separated tag names, used as a virtual form attribute.
  def tag_list
    @tag_list || tags.sort_by(&:name).map(&:name).join(", ")
  end

  def tag_list=(value)
    @tag_list = value
  end

  # What to show when the page title hasn't been set (yet).
  def display_title
    title.presence || host || url
  end

  def host
    URI.parse(url.to_s).host
  rescue URI::InvalidURIError
    nil
  end

  private
    def within_account_limit
      return unless user
      limit = self.class.account_limit
      errors.add(:base, "You have reached the limit of #{limit} bookmarks. Delete or export old ones first.") if user.bookmarks.count >= limit
    end

    def owned_collection
      errors.add(:collection, "must belong to your account") if (collection_id.present? && collection.nil?) || (collection && collection.user_id != user_id)
    end

    def parsed_tag_names
      @tag_list.to_s.split(",").map { |name| Tag.normalize_value_for(:name, name) }.reject(&:blank?).uniq
    end

    def tag_list_within_limits
      return if @tag_list.nil?

      names = parsed_tag_names
      errors.add(:tag_list, "can have at most #{MAX_TAGS} tags") if names.size > MAX_TAGS
      errors.add(:tag_list, "tags must be #{Tag::NAME_MAX_LENGTH} characters or fewer") if names.any? { |name| name.length > Tag::NAME_MAX_LENGTH }
    end

    def apply_tag_list
      return if @tag_list.nil?

      cache = @tag_cache || {}
      self.tags = parsed_tag_names.map { |name| cache[name] ||= user.tags.find_or_create_by!(name: name) }
      @tag_list = nil
    end

    def fetch_metadata_later
      FetchBookmarkMetadataJob.perform_later(self) unless skip_metadata_fetch
    end

    def url_must_be_http
      return if url.blank?

      uri = URI.parse(url)
      errors.add(:url, "must be a valid HTTP or HTTPS address") unless uri.is_a?(URI::HTTP) && uri.host.present?
    rescue URI::InvalidURIError
      errors.add(:url, "must be a valid HTTP or HTTPS address")
    end
end
