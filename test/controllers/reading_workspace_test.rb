require "test_helper"

class ReadingWorkspaceTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @bookmark = bookmarks(:one)
    sign_in_as @user
  end

  test "reading filters search private notes and tags without duplicating rows" do
    @bookmark.update!(notes: "Unique private thought", tag_list: "research, unique-tag")
    get bookmarks_path(q: "private thought", filter: "unread")
    assert_select "#bookmark_#{@bookmark.id}", count: 1
    get bookmarks_path(q: "unique-tag")
    assert_select "#bookmark_#{@bookmark.id}", count: 1
    patch toggle_read_bookmark_path(@bookmark)
    assert @bookmark.reload.read?
    get bookmarks_path(filter: "unread")
    assert_select "#bookmark_#{@bookmark.id}", count: 0
    get bookmarks_path(filter: "read")
    assert_select "#bookmark_#{@bookmark.id}", count: 1
  end

  test "private notes save and render as plain text" do
    patch bookmark_path(@bookmark), params: { bookmark: { notes: "<script>danger()</script>" } }
    get bookmark_path(@bookmark)
    assert_select "#notes-heading", text: "Private notes"
    assert_includes response.body, "&lt;script&gt;danger()&lt;/script&gt;"
    assert_select "script", text: "danger()", count: 0
  end

  test "notes have a size limit" do
    patch bookmark_path(@bookmark), params: { bookmark: { notes: "a" * 10_001 } }
    assert_response :unprocessable_entity
    assert_nil @bookmark.reload.notes
  end

  test "reading and bulk actions cannot change another account" do
    foreign = bookmarks(:two)
    patch toggle_read_bookmark_path(foreign)
    assert_response :not_found
    post bulk_bookmarks_path, params: { ids: [ @bookmark.id, foreign.id ], bulk_action: "read" }
    assert @bookmark.reload.read?
    assert_not foreign.reload.read?
    post bulk_bookmarks_path, params: { ids: [ @bookmark.id ], bulk_action: "unread" }
    assert_not @bookmark.reload.read?
  end

  test "Turbo changes retain selection controls and remove rows outside the active filter" do
    patch toggle_favorite_bookmark_path(@bookmark), params: { selectable: "1" }, as: :turbo_stream
    assert_response :success
    assert_includes response.body, 'name="ids[]"'
    patch toggle_read_bookmark_path(@bookmark), params: { filter: "unread", selectable: "1" }, as: :turbo_stream
    assert_response :success
    assert_includes response.body, 'target="bookmarks-results"'
    assert_includes response.body, "Nothing matches those filters"
  end

  test "rediscovery chooses only current account active bookmarks" do
    get rediscover_bookmarks_path
    assert_redirected_to bookmark_path(@bookmark)
    @bookmark.archive!
    get rediscover_bookmarks_path
    assert_redirected_to bookmarks_path
  end

  test "notes and reading state export to JSON but never leak through public HTML or RSS" do
    @bookmark.update!(notes: "PRIVATE-NOTE-ONLY-123", favorite: true, read_at: Time.current)
    @user.enable_public_sharing!
    get export_bookmarks_path(format: :json)
    row = response.parsed_body.find { |bookmark| bookmark["id"] == @bookmark.id } || response.parsed_body.first
    assert_equal @bookmark.notes, row["notes"]
    assert row["read_at"].present?
    sign_out
    [ nil, :rss ].each do |format|
      get shared_bookmarks_path(token: @user.public_token, format: format)
      assert_response :success
      assert_not_includes response.body, "PRIVATE-NOTE-ONLY-123"
      assert_not_includes response.body, "read_at"
    end
  end

  test "API supports scoped updates reading filters and private notes" do
    token = issue_api_key(@user)
    headers = { Authorization: "Bearer #{token}" }
    patch api_v1_bookmark_path(@bookmark), headers: headers, params: { bookmark: { notes: "API note", read: true, favorite: true, user_id: users(:two).id } }, as: :json
    assert_response :success
    assert_equal "API note", response.parsed_body["notes"]
    assert_equal true, response.parsed_body["read"]
    assert_equal @user.id, @bookmark.reload.user_id
    patch api_v1_bookmark_path(bookmarks(:two)), headers: headers, params: { bookmark: { notes: "hijack" } }, as: :json
    assert_response :not_found
    get api_v1_bookmarks_path(filter: "read", q: "API note"), headers: headers, as: :json
    assert_response :success
    assert_equal [ @bookmark.id ], response.parsed_body["bookmarks"].map { |bookmark| bookmark["id"] }
    patch api_v1_bookmark_path(@bookmark), headers: headers, params: { bookmark: { read: false } }, as: :json
    assert_response :success
    assert_not @bookmark.reload.read?
  end
end
