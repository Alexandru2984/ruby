require "test_helper"

class PaletteControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:one) }

  test "searches only the signed-in account's active bookmarks" do
    users(:one).bookmarks.create!(url: "https://palette-archived.example/", title: "Rails archived", archived_at: Time.current)
    get palette_url(q: "rails")
    assert_response :success
    assert_select "[role=option] a[href=?]", visit_bookmark_path(bookmarks(:one))
    assert_select "a", text: /Rails archived/, count: 0
    get palette_url(q: "Hotwire")
    assert_select "a[href=?]", visit_bookmark_path(bookmarks(:two)), count: 0
  end

  test "filters actions and escapes the query" do
    get palette_url(q: "<img src=x onerror=alert(1)>")
    assert_no_match "<img src=x", response.body
    assert_match "&lt;img", response.body
    get palette_url(q: "stats")
    assert_select "[role=option] a", text: "Stats"
    assert_select "[role=option] a", text: "Settings", count: 0
  end

  test "shows recent bookmarks and every action without a query, privately" do
    get palette_url
    assert_select "[role=option]", minimum: 2
    assert_equal "private, no-store", response.headers["Cache-Control"]
  end

  test "requires authentication" do
    sign_out
    get palette_url
    assert_redirected_to new_session_url
  end
end
