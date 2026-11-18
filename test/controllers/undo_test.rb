require "test_helper"

class UndoTest < ActionDispatch::IntegrationTest
  setup do
    @bookmark = bookmarks(:one)
    sign_in_as users(:one)
  end

  test "archiving offers an undo that returns to the same view" do
    patch archive_bookmark_url(@bookmark), params: { filter: "unread" }
    follow_redirect!
    assert_select "#notice", /Bookmark archived/ do
      assert_select "form[action='#{unarchive_bookmark_path(@bookmark)}'] input[name=undo][value='1']"
      assert_select "form input[name=filter][value=unread]"
      assert_select "button", "Undo"
    end

    patch unarchive_bookmark_url(@bookmark), params: { undo: "1", filter: "unread" }
    assert_redirected_to bookmarks_url(filter: "unread")
    assert_equal "Undone. The bookmark is back.", flash[:notice]
    assert_not @bookmark.reload.archived?
    follow_redirect!
    assert_select "#notice button", text: "Undo", count: 0
  end

  test "snoozing offers an undo" do
    patch snooze_bookmark_url(@bookmark), params: { for: "1w" }
    follow_redirect!
    assert_select "#notice form[action='#{unsnooze_bookmark_path(@bookmark)}'] button", "Undo"
    patch unsnooze_bookmark_url(@bookmark), params: { undo: "1" }
    assert_equal "Undone. The bookmark is back.", flash[:notice]
    assert_nil @bookmark.reload.snoozed_until
  end

  test "the undo button cannot act on another account's bookmark" do
    patch unarchive_bookmark_url(bookmarks(:two)), params: { undo: "1" }
    assert_response :not_found
  end
end
