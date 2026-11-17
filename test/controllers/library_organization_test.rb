require "test_helper"

class LibraryOrganizationTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @mine = @user.collections.create!(name: "Reading", description: "Private folder")
    @foreign = users(:two).collections.create!(name: "Other private folder")
    @bookmark = bookmarks(:one)
    sign_in_as @user
  end

  test "organizer and forms expose only this account" do
    get library_path
    assert_response :success
    assert_includes response.body, "Reading"
    assert_not_includes response.body, "Other private folder"
    [ new_collection_path, edit_collection_path(@mine), new_saved_search_path ].each do |path|
      get path
      assert_response :success
    end
    get edit_collection_path(@foreign)
    assert_response :not_found
  end

  test "collections scope the library and cannot cross account boundaries" do
    @bookmark.update!(collection: @mine)
    get bookmarks_path(collection_id: @mine.id)
    assert_select "#bookmark_#{@bookmark.id}", count: 1
    get bookmarks_path(collection_id: @foreign.id)
    assert_response :not_found
    patch bookmark_path(@bookmark), params: { bookmark: { collection_id: @foreign.id } }
    assert_response :unprocessable_entity
    patch bookmark_path(@bookmark), params: { bookmark: { collection_id: 999999999 } }
    assert_response :unprocessable_entity
    assert_equal @mine.id, @bookmark.reload.collection_id
  end

  test "database enforces collection ownership even without model validation" do
    assert_raises(ActiveRecord::InvalidForeignKey) { @bookmark.update_columns(collection_id: @foreign.id) }
    assert_nil @bookmark.reload.collection_id
  end

  test "removing a collection preserves bookmarks and saved views" do
    @bookmark.update!(collection: @mine)
    view = @user.saved_searches.create!(name: "Reader", collection: @mine, filters: { "filter" => "unread" })
    assert_no_difference("Bookmark.count") { delete collection_path(@mine) }
    assert_redirected_to library_path(anchor: "collections")
    assert_nil @bookmark.reload.collection_id
    assert_nil view.reload.collection_id
    assert_equal "unread", view.filters["filter"]
  end

  test "bulk moves only selected own bookmarks and refuses foreign collections" do
    post bulk_bookmarks_path, params: { ids: [ @bookmark.id, bookmarks(:two).id ], bulk_action: "move", target_collection_id: @mine.id }
    assert_equal @mine.id, @bookmark.reload.collection_id
    assert_nil bookmarks(:two).reload.collection_id
    post bulk_bookmarks_path, params: { ids: [ @bookmark.id ], bulk_action: "move", target_collection_id: @foreign.id }
    assert_response :not_found
    post bulk_bookmarks_path, params: { ids: [ @bookmark.id ], bulk_action: "move", target_collection_id: "" }
    assert_nil @bookmark.reload.collection_id
  end

  test "saved views replay only validated local owner filters" do
    post saved_searches_path, params: { saved_search: { name: "My reader", collection_id: @mine.id, filters: { q: "rails", filter: "unread", sort: "oldest", host: "evil.example" } } }
    assert_redirected_to library_path(anchor: "views")
    view = @user.saved_searches.last
    get saved_search_path(view)
    assert_redirected_to bookmarks_path(q: "rails", filter: "unread", sort: "oldest", collection_id: @mine.id)
    foreign = users(:two).saved_searches.create!(name: "Foreign", filters: {})
    delete saved_search_path(foreign)
    assert_response :not_found
    patch saved_search_path(view), params: { saved_search: { collection_id: @foreign.id } }
    assert_response :unprocessable_entity
  end

  test "invalid saved filters and duplicate names are validation errors" do
    view = @user.saved_searches.new(name: "Bad", filters: { "sort" => "SQL injection", "url" => "https://evil.example" })
    assert_not view.valid?
    post collections_path, params: { collection: { name: "reading", user_id: users(:two).id } }
    assert_response :unprocessable_entity
    assert_equal 1, @user.collections.count
  end

  test "rename and merge tags preserve links and update saved filters" do
    @bookmark.update!(tag_list: "ruby, rails")
    view = @user.saved_searches.create!(name: "Ruby reader", filters: { "tag" => "Ruby" })
    ruby = @user.tags.find_by!(name: "ruby")
    assert_no_difference("Bookmark.count") { patch tag_path(ruby), params: { tag: { name: "rails" } } }
    assert_redirected_to library_path(anchor: "tags")
    assert_equal [ "rails" ], @bookmark.tags.reload.pluck(:name)
    assert_equal "rails", view.reload.filters["tag"]
    rails = @user.tags.find_by!(name: "rails")
    patch tag_path(rails), params: { tag: { name: "Frameworks" } }
    assert_equal "frameworks", view.reload.filters["tag"]
    patch tag_path(rails), params: { tag: { name: "" } }
    assert_response :unprocessable_entity
    foreign = users(:two).tags.create!(name: "private")
    delete tag_path(foreign)
    assert_response :not_found
  end

  test "mutations preserve view context without relying on the referrer" do
    @bookmark.update!(collection: @mine)
    post bulk_bookmarks_path, params: { ids: [ @bookmark.id ], bulk_action: "favorite", collection_id: @mine.id, filter: "unread", q: "rails", sort: "oldest", host: "evil.example" }
    assert_redirected_to bookmarks_path(collection_id: @mine.id, filter: "unread", q: "rails", sort: "oldest")
  end

  test "private collections and saved views are absent from public sharing" do
    @bookmark.update!(collection: @mine, favorite: true)
    @user.enable_public_sharing!
    get shared_bookmarks_path(token: @user.public_token)
    assert_response :success
    assert_not_includes response.body, "Private folder"
    assert_not_includes response.body, "Reading"
  end

  test "API uses collection filters with the same ownership restrictions" do
    raw = issue_api_key(@user)
    headers = { Authorization: "Bearer #{raw}" }
    patch api_v1_bookmark_path(@bookmark), params: { bookmark: { collection_id: @mine.id } }, headers: headers, as: :json
    assert_response :success
    assert_equal "Reading", response.parsed_body["collection"]["name"]
    patch api_v1_bookmark_path(@bookmark), params: { bookmark: { collection_id: @foreign.id } }, headers: headers, as: :json
    assert_response :unprocessable_entity
    get api_v1_bookmarks_path(collection_id: @foreign.id), headers: headers, as: :json
    assert_response :not_found
  end
end
