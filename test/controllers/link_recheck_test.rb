require "test_helper"

class LinkRecheckTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    sign_in_as users(:one)
    @bookmark = bookmarks(:one)
  end

  test "queues a check and starts the cooldown" do
    assert_enqueued_with(job: CheckBookmarkLinkJob, args: [ @bookmark ]) do
      patch recheck_bookmark_url(@bookmark)
    end
    assert_redirected_to bookmark_url(@bookmark)
    assert_in_delta Time.current, @bookmark.reload.link_checked_at, 5
  end

  test "refuses a second check during the cooldown" do
    @bookmark.update_columns(link_checked_at: 2.minutes.ago)
    assert_no_enqueued_jobs(only: CheckBookmarkLinkJob) { patch recheck_bookmark_url(@bookmark) }
    assert_match "Try again", flash[:alert]
  end

  test "cannot recheck another account's bookmark" do
    assert_no_enqueued_jobs(only: CheckBookmarkLinkJob) { patch recheck_bookmark_url(bookmarks(:two)) }
    assert_response :not_found
  end
end
