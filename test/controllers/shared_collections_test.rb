require "test_helper"

class SharedCollectionsTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:one)
    @collection = @owner.collections.create!(name: "Reading club", description: "Links for Thursday")
    @public = @owner.bookmarks.create!(url: "https://shared-collection.example/", title: "Public pick", notes: "PRIVATE-COLLECTION-NOTE", collection: @collection, tag_list: "club")
    @archived = @owner.bookmarks.create!(url: "https://archived-pick.example/", title: "Archived pick", collection: @collection, archived_at: Time.current)
    @outside = @owner.bookmarks.create!(url: "https://not-in-collection.example/", title: "Unfiled pick")
  end

  test "owner can share, rotate and stop sharing a collection" do
    sign_in_as @owner
    post collection_share_url(@collection)
    assert_redirected_to library_url(anchor: "collection_#{@collection.id}")
    first = @collection.reload.share_token
    assert_equal 32, first.length

    post collection_share_url(@collection)
    assert_match "old link no longer works", flash[:notice]
    second = @collection.reload.share_token
    assert_not_equal first, second
    sign_out
    get shared_collection_url(token: first)
    assert_response :not_found
    get shared_collection_url(token: second)
    assert_response :success

    sign_in_as @owner
    delete collection_share_url(@collection)
    assert_not @collection.reload.shared?
    sign_out
    get shared_collection_url(token: second)
    assert_response :not_found
  end

  test "visitors see only active links of that collection and never notes or the owner" do
    @collection.share!
    get shared_collection_url(token: @collection.share_token)
    assert_response :success
    assert_select "h1", "Reading club"
    assert_select "a[href=?]", @public.url
    assert_no_match "PRIVATE-COLLECTION-NOTE", response.body
    assert_no_match "Archived pick", response.body
    assert_no_match "Unfiled pick", response.body
    assert_no_match @owner.email_address, response.body
    assert_equal "noindex, nofollow, noarchive", response.headers["X-Robots-Tag"]
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_match "script-src 'self'", response.headers["Content-Security-Policy"]
    assert_select "body[data-turbo=false]"

    get shared_collection_url(token: @collection.share_token, format: :rss)
    assert_response :success
    feed = Nokogiri::XML(response.body)
    assert_equal [ "Public pick" ], feed.css("item title").map(&:text)
    assert_no_match "PRIVATE-COLLECTION-NOTE", response.body
  end

  test "unknown, malformed and unshared tokens are not found" do
    get shared_collection_url(token: "x" * 32)
    assert_response :not_found
    get shared_collection_url(token: "short")
    assert_response :not_found
    get shared_collection_url(token: "")
    assert_response :not_found
  end

  test "cannot share another account's collection" do
    other = users(:two).collections.create!(name: "Not yours")
    sign_in_as @owner
    post collection_share_url(other)
    assert_response :not_found
    assert_not other.reload.shared?
  end

  test "sharing requires sign-in" do
    post collection_share_url(@collection)
    assert_redirected_to new_session_url
    assert_not @collection.reload.shared?
  end

  test "library shows the secret link only to its owner" do
    @collection.share!
    sign_in_as @owner
    get library_url
    assert_select "input[readonly][value=?]", shared_collection_url(token: @collection.share_token)
    sign_out
    sign_in_as users(:two)
    get library_url
    assert_no_match @collection.share_token, response.body
  end
end
