require "test_helper"

class QuickSaveTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
  end

  test "quick add saves a bare domain and returns to the library" do
    assert_difference("@user.bookmarks.count") do
      post bookmarks_url, params: { quick: "1", bookmark: { url: "quick-save.example/article" } }
    end
    assert_redirected_to bookmarks_url
    assert @user.bookmarks.exists?(url: "https://quick-save.example/article")
    follow_redirect!
    assert_match "Saved.", response.body
  end

  test "quick add reports invalid links without leaving the library" do
    assert_no_difference("Bookmark.count") do
      post bookmarks_url, params: { quick: "1", bookmark: { url: "javascript:alert(1)" } }
    end
    assert_redirected_to bookmarks_url
    assert_match "valid HTTP", flash[:alert]
  end

  test "saving a link twice opens the existing bookmark" do
    existing = bookmarks(:one)
    assert_no_difference("Bookmark.count") do
      post bookmarks_url, params: { bookmark: { url: existing.url.upcase.sub("HTTPS://", "https://") } }
    end
    assert_redirected_to bookmark_url(existing)
    assert_match "Already in your library", flash[:notice]
  end

  test "duplicate detection is scoped to the signed-in account" do
    other = bookmarks(:two)
    assert_difference("@user.bookmarks.count") do
      post bookmarks_url, params: { bookmark: { url: other.url } }
    end
    assert_not_equal other, @user.bookmarks.last
  end

  test "share target extracts the link from shared text" do
    get new_bookmark_url, params: { title: "Shared title", text: "Look at this https://shared.example/post?id=4 so good" }
    assert_response :success
    assert_select "input[name='bookmark[url]'][value='https://shared.example/post?id=4']"
    assert_select "input[name='bookmark[title]'][value='Shared title']"
  end

  test "prefilled form warns about an existing bookmark" do
    get new_bookmark_url, params: { url: bookmarks(:one).url }
    assert_select "[role=status]", /Already in your library/
    get new_bookmark_url, params: { url: bookmarks(:two).url }
    assert_select "[role=status]", count: 0
  end

  test "detail page offers delete with confirmation" do
    get bookmark_url(bookmarks(:one))
    assert_select "button[data-turbo-confirm]", text: "Delete bookmark"
    assert_select "a", text: "Details", count: 0
  end
end
