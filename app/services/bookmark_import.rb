# Imports bookmarks into an account from either
#
# * a browser export (NETSCAPE-Bookmark-file-1 HTML, as produced by
#   Chrome/Firefox/Safari and this app's own HTML export), or
# * this app's JSON export, which also restores private notes, reading state,
#   favorites, archive, visits and collections.
#
# Duplicate, invalid and over-limit entries are counted but never abort the
# run. One run saves at most MAX_IMPORTS bookmarks; because duplicates are
# skipped, importing the same file again continues where the last run stopped.
# A dry run validates every entry without writing anything (no transaction,
# so it never holds the database write lock) and reports what would happen.
class BookmarkImport
  class InvalidFile < StandardError; end

  MAX_ENTRIES = 10_000
  MAX_IMPORTS = 500
  SAMPLE_SIZE = 5
  EARLIEST = Time.utc(1990)
  MAX_VISITS = 1_000_000

  Result = Struct.new(:format, :imported, :duplicates, :invalid, :over_limit, :ignored, :deferred,
                      :notes, :read, :favorites, :archived, :new_collections, :sample, keyword_init: true) do
    def skipped = duplicates + invalid + over_limit
    def json? = format == :json
  end

  def self.call(...) = new(...).call

  def initialize(user:, data:, dry_run: false)
    @user = user
    @data = data.to_s
    @dry_run = dry_run
  end

  def call
    entries = json? ? json_entries : html_entries
    @result = Result.new(format: json? ? :json : :html, imported: 0, duplicates: 0, invalid: 0, over_limit: 0,
                         ignored: [ entries.size - MAX_ENTRIES, 0 ].max, deferred: 0,
                         notes: 0, read: 0, favorites: 0, archived: 0, new_collections: [], sample: [])
    @remaining = Bookmark.account_limit - @user.bookmarks.count
    @seen = @user.bookmarks.pluck(:url).to_set
    @collections = @user.collections.index_by { |collection| collection.name.downcase }
    @tags = @user.tags.index_by(&:name)
    entries.first(MAX_ENTRIES).each { |entry| import(entry) }
    @result
  end

  private
    def json?
      @json = utf8.delete_prefix("\uFEFF").lstrip.start_with?("[", "{") if @json.nil?
      @json
    end

    def utf8
      @utf8 ||= @data.dup.force_encoding(Encoding::UTF_8).scrub
    end

    def import(entry)
      return @result.invalid += 1 if entry.nil?

      collection_name = entry.delete(:collection_name)
      bookmark = Bookmark.new(user: @user, **entry.compact)
      bookmark.skip_metadata_fetch = json? && bookmark.title.present?

      # Known URLs plus those seen earlier in the file, which a dry run never saves.
      return @result.duplicates += 1 if @seen.include?(bookmark.url)
      return @result.over_limit += 1 if @remaining <= 0
      return @result.deferred += 1 if @result.imported >= MAX_IMPORTS
      unless bookmark.valid?
        return bookmark.errors.of_kind?(:url, :taken) ? @result.duplicates += 1 : @result.invalid += 1
      end
      @seen << bookmark.url

      if @dry_run
        note_new_collection(collection_name)
      else
        bookmark.collection = collection_for(collection_name)
        bookmark.tag_cache = @tags
        # Already validated above; the unique index still guards against a
        # concurrent save of the same URL.
        begin
          bookmark.save!(validate: false)
        rescue ActiveRecord::RecordNotUnique
          return @result.duplicates += 1
        end
      end

      @remaining -= 1
      record(bookmark)
    end

    def record(bookmark)
      @result.imported += 1
      @result.notes += 1 if bookmark.notes.present?
      @result.read += 1 if bookmark.read_at
      @result.favorites += 1 if bookmark.favorite?
      @result.archived += 1 if bookmark.archived_at
      @result.sample << { title: bookmark.display_title, host: bookmark.host } if @result.sample.size < SAMPLE_SIZE
    end

    def collection_key(name)
      name&.strip&.squeeze(" ")&.first(64)&.presence
    end

    def note_new_collection(name)
      name = collection_key(name)
      return if name.nil? || @collections.key?(name.downcase)
      @collections[name.downcase] = nil
      @result.new_collections << name
    end

    # Reuses a collection with the same name (case-insensitively). If one cannot
    # be created (for example at the collection cap) the bookmark stays unfiled.
    def collection_for(name)
      name = collection_key(name)
      return if name.nil?
      @collections.fetch(name.downcase) do
        collection = @user.collections.create(name: name)
        @result.new_collections << name if collection.persisted?
        @collections[name.downcase] = collection.persisted? ? collection : nil
      end
    end

    # --- browser bookmarks (HTML) ---

    # Non-web links (javascript: bookmarklets, place: queries, ftp:) are not
    # bookmarks this app can hold and are not counted at all.
    def html_entries
      Nokogiri::HTML(@data).css("a[href]").filter_map do |link|
        url = link["href"].to_s
        next unless url.match?(%r{\Ahttps?://}i)
        {
          url: url,
          title: link.text.strip.truncate(255).presence,
          description: description_for(link),
          tag_list: link["tags"],
          created_at: unix_time(link["add_date"])
        }
      end
    end

    # In the Netscape format a <DD> holding the description follows the <DT>
    # that wraps the link. Browsers omit closing tags, so look for the <dd>
    # both as the parent's next sibling and as the link's own.
    def description_for(link)
      candidate = [ link.next_element, link.parent&.next_element ].compact.find { |node| node.name == "dd" }
      candidate&.text&.strip&.truncate(2000).presence
    end

    # ADD_DATE is Unix seconds, but some exporters write milliseconds or
    # microseconds. Anything outside 1990..now is ignored rather than letting a
    # crafted file pin bookmarks to the top of "newest" forever.
    def unix_time(value)
      raw = Integer(value.to_s, 10)
      candidate = [ raw, raw / 1_000, raw / 1_000_000 ].find { |seconds| seconds.between?(EARLIEST.to_i, Time.current.to_i) }
      Time.zone.at(candidate) if candidate
    rescue ArgumentError
      nil
    end

    # --- this app's JSON export ---

    def json_entries
      parsed = JSON.parse(utf8.delete_prefix("\uFEFF"), max_nesting: 6)
      items = parsed.is_a?(Hash) ? parsed["bookmarks"] : parsed
      raise InvalidFile, "This JSON file is not a bookmarks export." unless items.is_a?(Array)
      items.map { |item| item.is_a?(Hash) ? json_entry(item) : nil }
    rescue JSON::ParserError
      raise InvalidFile, "This file is not valid JSON."
    end

    def json_entry(item)
      url = text(item["url"])
      return if url.nil?
      {
        url: url,
        title: text(item["title"])&.truncate(255),
        description: text(item["description"])&.truncate(2000),
        notes: text(item["notes"]),
        tag_list: tag_list(item["tags"]),
        favorite: item["favorite"] == true,
        read_at: iso_time(item["read_at"]),
        archived_at: item["archived"] == true ? Time.current : nil,
        visits_count: item["visits"].is_a?(Integer) ? item["visits"].clamp(0, MAX_VISITS) : nil,
        last_visited_at: iso_time(item["last_visited_at"]),
        snoozed_until: snooze_time(item["snoozed_until"]),
        created_at: iso_time(item["created_at"]),
        collection_name: text(item["collection"])
      }
    end

    def text(value)
      value.strip.presence if value.is_a?(String)
    end

    def tag_list(value)
      case value
      when Array then value.grep(String).join(",")
      when String then value
      end
    end

    # Only a reminder that is still ahead is worth restoring.
    def snooze_time(value)
      time = Time.zone.iso8601(value) if value.is_a?(String)
      time if time&.between?(Time.current, Bookmark::MAX_SNOOZE.from_now)
    rescue ArgumentError
      nil
    end

    def iso_time(value)
      return unless value.is_a?(String)
      time = Time.zone.iso8601(value)
      time if time.between?(EARLIEST, Time.current)
    rescue ArgumentError
      nil
    end
end
