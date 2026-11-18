require "test_helper"

class BookmarkImportTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @user = users(:one)
    @html = file_fixture("netscape_bookmarks.html").read
  end

  test "imports valid entries with titles, tags, descriptions and original dates" do
    result = nil
    assert_difference("@user.bookmarks.count", 2) do
      result = BookmarkImport.call(user: @user, data: @html)
    end

    assert_equal 2, result.imported
    assert_equal 1, result.skipped

    imported = @user.bookmarks.find_by!(url: "https://imported-one.example.com/")
    assert_equal "Imported One", imported.title
    assert_equal "First imported bookmark", imported.description
    assert_equal %w[imported reading], imported.tags.map(&:name).sort
    assert_equal Time.zone.at(1_700_000_000), imported.created_at
  end

  test "skips duplicates on re-import" do
    BookmarkImport.call(user: @user, data: @html)

    assert_no_difference("@user.bookmarks.count") do
      result = BookmarkImport.call(user: @user, data: @html)
      assert_equal 0, result.imported
    end
  end

  test "ignores non-http links entirely" do
    BookmarkImport.call(user: @user, data: @html)
    assert_not @user.bookmarks.exists?(url: "ftp://bad.example.com/")
  end

  test "handles files with no links" do
    result = BookmarkImport.call(user: @user, data: "<html><body>nothing here</body></html>")
    assert_equal 0, result.imported
    assert_equal 0, result.skipped
  end

  test "ignores implausible dates and converts millisecond timestamps" do
    html = <<~HTML
      <DL><DT><A HREF="https://future.example/" ADD_DATE="99999999999">Future</A>
      <DT><A HREF="https://millis.example/" ADD_DATE="1700000000000">Millis</A>
      <DT><A HREF="https://garbage.example/" ADD_DATE="soon">Garbage</A></DL>
    HTML
    freeze_time do
      BookmarkImport.call(user: @user, data: html)
      assert_equal Time.current, @user.bookmarks.find_by!(url: "https://future.example/").created_at
      assert_equal Time.zone.at(1_700_000_000), @user.bookmarks.find_by!(url: "https://millis.example/").created_at
      assert_equal Time.current, @user.bookmarks.find_by!(url: "https://garbage.example/").created_at
    end
  end

  test "stops importing at the account bookmark limit" do
    limit = @user.bookmarks.count + 1
    with_env("MAX_BOOKMARKS_PER_USER" => limit.to_s) do
      result = BookmarkImport.call(user: @user, data: @html)
      assert_equal 1, result.imported
      assert_equal 2, result.skipped
      assert_equal limit, @user.bookmarks.count
    end
  end

  test "restores this app's JSON export with notes, reading state, archive and collections" do
    source = users(:two)
    shelf = source.collections.create!(name: "Deep Dives")
    original = source.bookmarks.create!(url: "https://restore.example/a", title: "Restore A", description: "Desc", notes: "Private takeaway",
                                        tag_list: "alpha, beta", favorite: true, read_at: 2.days.ago, collection: shelf,
                                        created_at: 3.weeks.ago, visits_count: 4, last_visited_at: 1.day.ago)
    source.bookmarks.create!(url: "https://restore.example/b", title: "Restore B", archived_at: Time.current)
    json = BookmarkExport.to_json(source.bookmarks.where("url LIKE ?", "https://restore.example/%").includes(:tags, :collection).newest_first)

    result = nil
    assert_no_enqueued_jobs(only: FetchBookmarkMetadataJob) do
      assert_difference -> { @user.bookmarks.count } => 2, -> { @user.collections.count } => 1 do
        result = BookmarkImport.call(user: @user, data: json)
      end
    end

    assert result.json?
    assert_equal [ 2, 0, 0, 1, 1, 1, 1 ], [ result.imported, result.skipped, result.ignored, result.notes, result.read, result.favorites, result.archived ]
    assert_equal [ "Deep Dives" ], result.new_collections
    restored = @user.bookmarks.find_by!(url: original.url)
    assert_equal [ "Restore A", "Desc", "Private takeaway", true, 4 ], [ restored.title, restored.description, restored.notes, restored.favorite?, restored.visits_count ]
    assert_equal %w[alpha beta], restored.tags.map(&:name).sort
    assert_equal "Deep Dives", restored.collection.name
    assert_equal @user, restored.collection.user
    assert_in_delta original.read_at, restored.read_at, 1
    assert_in_delta original.created_at, restored.created_at, 1
    assert_in_delta original.last_visited_at, restored.last_visited_at, 1
    assert @user.bookmarks.find_by!(url: "https://restore.example/b").archived?

    again = BookmarkImport.call(user: @user, data: json)
    assert_equal [ 0, 2 ], [ again.imported, again.duplicates ]
  end

  test "a dry run reports exactly what an import does and writes nothing" do
    json = [
      { url: "https://dry.example/1", title: "One", notes: "n", collection: "Fresh shelf", tags: [ "x" ] },
      { url: "https://dry.example/1", title: "Repeat in the same file" },
      { url: bookmarks(:one).url, title: "Already saved" },
      { url: "javascript:alert(1)", title: "Not a web link" },
      { url: "https://dry.example/2", tags: (1..25).map { |n| "t#{n}" } },
      "not an object",
      { title: "No URL" }
    ].to_json

    preview = nil
    assert_no_difference [ -> { @user.bookmarks.count }, -> { @user.collections.count }, -> { @user.tags.count } ] do
      preview = BookmarkImport.call(user: @user, data: json, dry_run: true)
    end
    assert_no_enqueued_jobs { BookmarkImport.call(user: @user, data: json, dry_run: true) }

    real = BookmarkImport.call(user: @user, data: json)
    fields = ->(result) { result.to_h.except(:sample) }
    assert_equal fields.call(real), fields.call(preview)
    assert_equal [ 1, 2, 4 ], [ preview.imported, preview.duplicates, preview.invalid ]
    assert_equal [ "Fresh shelf" ], preview.new_collections
    assert_equal [ { title: "One", host: "dry.example" } ], preview.sample
  end

  test "reuses collections case-insensitively and leaves entries unfiled when none can be created" do
    @user.collections.create!(name: "Reading")
    json = [ { url: "https://shelf.example/1", collection: "  reading " }, { url: "https://shelf.example/2", collection: "x" * 80 } ].to_json
    assert_no_difference -> { @user.collections.where(name: "Reading").count } do
      BookmarkImport.call(user: @user, data: json)
    end
    assert_equal "Reading", @user.bookmarks.find_by!(url: "https://shelf.example/1").collection.name
    assert_equal "x" * 64, @user.bookmarks.find_by!(url: "https://shelf.example/2").collection.name

    (100 - @user.collections.count).times { |n| @user.collections.create!(name: "Shelf #{n}") }
    BookmarkImport.call(user: @user, data: [ { url: "https://shelf.example/3", collection: "Over the cap" } ].to_json)
    assert_nil @user.bookmarks.find_by!(url: "https://shelf.example/3").collection
  end

  test "rejects JSON that is not a bookmarks export and ignores bad field types" do
    assert_raises(BookmarkImport::InvalidFile) { BookmarkImport.call(user: @user, data: "{ not json") }
    assert_raises(BookmarkImport::InvalidFile) { BookmarkImport.call(user: @user, data: { "hello" => "world" }.to_json) }
    assert_raises(BookmarkImport::InvalidFile) { BookmarkImport.call(user: @user, data: "[" * 50 + "]" * 50) }

    json = { bookmarks: [ { url: "https://types.example/", title: 42, favorite: "yes", archived: 1, visits: -5,
                            read_at: "tomorrow", created_at: "2999-01-01T00:00:00Z", tags: { a: 1 } } ] }.to_json
    result = BookmarkImport.call(user: @user, data: "\uFEFF#{json}")
    assert_equal 1, result.imported
    bookmark = @user.bookmarks.find_by!(url: "https://types.example/")
    assert_nil bookmark.title
    assert_not bookmark.favorite?
    assert_not bookmark.archived?
    assert_not bookmark.read?
    assert_equal 0, bookmark.visits_count
    assert_in_delta Time.current, bookmark.created_at, 5
    assert_empty bookmark.tags
  end

  test "restores a reminder that is still ahead and drops stale or far-off ones" do
    json = [
      { url: "https://snooze.example/ahead", snoozed_until: 2.days.from_now.iso8601 },
      { url: "https://snooze.example/past", snoozed_until: 2.days.ago.iso8601 },
      { url: "https://snooze.example/far", snoozed_until: 5.years.from_now.iso8601 }
    ].to_json
    BookmarkImport.call(user: @user, data: json)
    assert_in_delta 2.days.from_now, @user.bookmarks.find_by!(url: "https://snooze.example/ahead").snoozed_until, 5
    assert_nil @user.bookmarks.find_by!(url: "https://snooze.example/past").snoozed_until
    assert_nil @user.bookmarks.find_by!(url: "https://snooze.example/far").snoozed_until
  end

  test "saves at most MAX_IMPORTS per run and continues on the next run" do
    stub_const(BookmarkImport, :MAX_IMPORTS, 2) do
      json = (1..3).map { |n| { url: "https://batch.example/#{n}" } }.to_json
      first = BookmarkImport.call(user: @user, data: json)
      assert_equal [ 2, 1 ], [ first.imported, first.deferred ]
      second = BookmarkImport.call(user: @user, data: json)
      assert_equal [ 1, 2, 0 ], [ second.imported, second.duplicates, second.deferred ]
    end
  end

  private
    def stub_const(owner, name, value)
      original = owner.const_get(name)
      owner.send(:remove_const, name)
      owner.const_set(name, value)
      yield
    ensure
      owner.send(:remove_const, name)
      owner.const_set(name, original)
    end
end
