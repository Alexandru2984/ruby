require "test_helper"

class CheckBookmarkLinkJobTest < ActiveJob::TestCase
  def with_check_result(result)
    LinkChecker.singleton_class.alias_method :__original_check, :check
    LinkChecker.define_singleton_method(:check) { |_url| result }
    yield
  ensure
    LinkChecker.singleton_class.alias_method :check, :__original_check
    LinkChecker.singleton_class.remove_method :__original_check
  end

  test "records a broken link" do
    bookmark = bookmarks(:one)

    with_check_result(LinkChecker::Result.new(status: "broken", code: 404)) do
      CheckBookmarkLinkJob.perform_now(bookmark)
    end

    bookmark.reload
    assert bookmark.link_broken?
    assert_not_nil bookmark.link_checked_at
  end

  test "records a healthy link and clears prior broken state" do
    bookmark = bookmarks(:one)
    bookmark.update_columns(link_status: "broken")

    with_check_result(LinkChecker::Result.new(status: "ok", code: 200)) do
      CheckBookmarkLinkJob.perform_now(bookmark)
    end

    assert_not bookmark.reload.link_broken?
  end

  test "fan-out job checks each distinct active URL once" do
    bookmarks(:two).archive!
    users(:two).bookmarks.create!(url: bookmarks(:one).url)

    assert_enqueued_jobs Bookmark.active.distinct.count(:url), only: CheckLinkJob do
      CheckAllBookmarkLinksJob.perform_now
    end
    assert_enqueued_with(job: CheckLinkJob, args: [ bookmarks(:one).url ])
  end

  test "fan-out spaces requests to the same host" do
    Bookmark.update_all(archived_at: Time.current)
    user = users(:one)
    3.times { |index| user.bookmarks.create!(url: "https://same-host.example/#{index}") }
    user.bookmarks.create!(url: "https://other-host.example/")

    freeze_time do
      CheckAllBookmarkLinksJob.perform_now
      waits = enqueued_jobs.select { |job| job["job_class"] == "CheckLinkJob" }.to_h do |job|
        [ job["arguments"].first, (job["scheduled_at"] ? Time.iso8601(job["scheduled_at"]) - Time.current : 0).round ]
      end
      assert_equal [ 0, 10, 20 ], waits.select { |url, _| url.include?("same-host") }.values.sort
      assert_equal 0, waits.fetch("https://other-host.example/")
    end
  end

  test "a URL check updates every active bookmark with that URL" do
    shared = users(:two).bookmarks.create!(url: bookmarks(:one).url)
    archived = users(:two).bookmarks.create!(url: "https://archived.example/", archived_at: Time.current)

    with_check_result(LinkChecker::Result.new(status: "broken", code: 410)) do
      CheckLinkJob.perform_now(bookmarks(:one).url)
      CheckLinkJob.perform_now(archived.url)
    end

    assert bookmarks(:one).reload.link_broken?
    assert shared.reload.link_broken?
    assert_nil archived.reload.link_status
  end
end
