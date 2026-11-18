require "test_helper"

class SnoozeTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @bookmark = bookmarks(:one)
    @bookmark.update!(read_at: nil)
    sign_in_as @user
  end

  test "snoozing hides a link from the reading views until it is due" do
    patch snooze_bookmark_url(@bookmark), params: { for: "3d", filter: "unread" }
    assert_redirected_to bookmarks_url(filter: "unread")
    assert_in_delta 3.days.from_now, @bookmark.reload.snoozed_until, 5
    assert_match "It comes back in 3 days", flash[:notice]

    get bookmarks_url
    assert_select "##{dom_id(@bookmark)}", count: 0
    assert_select "a[aria-current]", text: "All"
    assert_select "a", text: "Snoozed · 1"
    get bookmarks_url(filter: "unread")
    assert_select "##{dom_id(@bookmark)}", count: 0

    get bookmarks_url(filter: "snoozed")
    assert_select "##{dom_id(@bookmark)}" do
      assert_select "span", text: /Snoozed · back in 3 days/
      assert_select "form[action='#{unsnooze_bookmark_path(@bookmark)}']"
    end
    # Searching and other filters still find it.
    get bookmarks_url(q: @bookmark.title)
    assert_select "##{dom_id(@bookmark)}"

    travel 3.days + 1.minute do
      get bookmarks_url
      assert_select "#back-from-snooze ##{dom_id(@bookmark, :snooze)}", text: /#{Regexp.escape(@bookmark.display_title)}/
      assert_select "##{dom_id(@bookmark)}"
      get bookmarks_url(filter: "snoozed")
      assert_select "##{dom_id(@bookmark)}", count: 0
      get bookmarks_url(q: "anything")
      assert_select "#back-from-snooze", count: 0
    end
  end

  test "a returning link can be marked read or dismissed from the panel" do
    @bookmark.update!(snoozed_until: 1.hour.ago)
    patch unsnooze_bookmark_url(@bookmark), params: { read: "1" }
    assert_redirected_to bookmarks_url
    assert @bookmark.reload.read?
    assert_nil @bookmark.snoozed_until

    @bookmark.update!(snoozed_until: 1.hour.ago, read_at: nil)
    patch unsnooze_bookmark_url(@bookmark)
    assert_equal "Reminder cleared.", flash[:notice]
    assert_not @bookmark.reload.read?
    get bookmarks_url
    assert_select "#back-from-snooze", count: 0
  end

  test "unsnoozing early, reading and archiving settle the reminder" do
    @bookmark.snooze!("1w")
    patch unsnooze_bookmark_url(@bookmark)
    assert_equal "Back in your reading list.", flash[:notice]
    assert_nil @bookmark.reload.snoozed_until

    @bookmark.snooze!("1d")
    patch toggle_read_bookmark_url(@bookmark)
    assert_nil @bookmark.reload.snoozed_until

    @bookmark.update!(read_at: nil)
    @bookmark.snooze!("1d")
    patch archive_bookmark_url(@bookmark)
    assert_nil @bookmark.reload.snoozed_until

    @bookmark.update!(archived_at: nil, snoozed_until: 1.day.from_now)
    post bulk_bookmarks_url, params: { ids: [ @bookmark.id ], bulk_action: "read" }
    assert_nil @bookmark.reload.snoozed_until
  end

  test "rejects unknown durations, archived links and other accounts" do
    patch snooze_bookmark_url(@bookmark), params: { for: "10y" }
    assert_equal "That bookmark cannot be snoozed like that.", flash[:alert]
    assert_nil @bookmark.reload.snoozed_until

    @bookmark.update!(archived_at: Time.current)
    patch snooze_bookmark_url(@bookmark), params: { for: "1d" }
    assert_nil @bookmark.reload.snoozed_until

    other = bookmarks(:two)
    assert_not_equal @user, other.user
    patch snooze_bookmark_url(other), params: { for: "1d" }
    assert_response :not_found
    patch unsnooze_bookmark_url(other)
    assert_response :not_found
    assert_nil other.reload.snoozed_until
  end

  test "counts, rediscovery and the oldest-unread prompt skip snoozed links" do
    @user.bookmarks.where.not(id: @bookmark.id).update_all(read_at: Time.current)
    @bookmark.snooze!("1d")
    get bookmarks_url
    assert_select "#library-counts a[href='#{bookmarks_path(filter: "unread")}'] span", text: "0"
    assert_nil ReadingInsights.new(@user).oldest_unread
    @user.bookmarks.where.not(id: @bookmark.id).update_all(archived_at: Time.current)
    get rediscover_bookmarks_url
    assert_redirected_to bookmarks_url
  end

  test "the API keeps listing snoozed links and reports when they return" do
    @bookmark.snooze!("1d")
    _token, raw = ApiToken.issue!(user: @user, name: "Snooze test", access: "read")
    get api_v1_bookmarks_url, headers: { "Authorization" => "Bearer #{raw}" }, as: :json
    row = response.parsed_body["bookmarks"].find { |entry| entry["id"] == @bookmark.id }
    assert_equal @bookmark.reload.snoozed_until.iso8601, row["snoozed_until"]
  end
end
