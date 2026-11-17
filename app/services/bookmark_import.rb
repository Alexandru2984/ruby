# Imports bookmarks from a browser export file (NETSCAPE-Bookmark-file-1
# HTML, as produced by Chrome/Firefox/Safari and this app's own export).
# Duplicate and invalid entries are counted but never abort the run.
class BookmarkImport
  Result = Struct.new(:imported, :skipped, keyword_init: true)

  MAX_LINKS = 1000

  def self.call(user:, html:)
    doc = Nokogiri::HTML(html.to_s)
    result = Result.new(imported: 0, skipped: 0)
    remaining = Bookmark.account_limit - user.bookmarks.count

    doc.css("a[href]").first(MAX_LINKS).each do |link|
      url = link["href"].to_s
      next unless url.match?(%r{\Ahttps?://}i)
      if remaining <= 0
        result.skipped += 1
        next
      end

      bookmark = user.bookmarks.new(
        url: url,
        title: link.text.strip.truncate(255).presence,
        description: description_for(link),
        tag_list: link["tags"]
      )

      added_at = timestamp_for(link["add_date"])
      bookmark.created_at = added_at if added_at

      if bookmark.save
        remaining -= 1
        result.imported += 1
      else
        result.skipped += 1
      end
    end

    result
  end

  EARLIEST = Time.utc(1990).to_i

  # ADD_DATE is Unix seconds, but some exporters write milliseconds or
  # microseconds. Anything outside 1990..now is ignored rather than letting a
  # crafted file pin bookmarks to the top of "newest" forever.
  def self.timestamp_for(value)
    raw = Integer(value.to_s, 10)
    now = Time.current.to_i
    candidate = [ raw, raw / 1_000, raw / 1_000_000 ].find { |seconds| seconds.between?(EARLIEST, now) }
    Time.zone.at(candidate) if candidate
  rescue ArgumentError
    nil
  end
  private_class_method :timestamp_for

  # In the Netscape format a <DD> holding the description follows the <DT>
  # that wraps the link. Browsers omit closing tags, so look for the <dd>
  # both as the parent's next sibling and as the link's own.
  def self.description_for(link)
    candidate = [ link.next_element, link.parent&.next_element ].compact.find { |node| node.name == "dd" }
    candidate&.text&.strip&.truncate(2000).presence
  end
  private_class_method :description_for
end
