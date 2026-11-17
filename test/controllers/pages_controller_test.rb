require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest
  test "public product page has canonical metadata without exposing a library" do
    user = users(:one)
    user.regenerate_api_token
    get about_path
    assert_response :success
    assert_equal "index, follow", response.headers["X-Robots-Tag"]
    assert_select "h1", /Keep the good parts/
    assert_select "link[rel='canonical'][href=?]", "https://ruby.micutu.com/about"
    assert_select "meta[property='og:title']"
    assert_not_includes response.body, bookmarks(:one).title
    assert_not_includes response.body, user.api_token
  end

  test "sitemap lists only the public product page" do
    get sitemap_path
    assert_response :success
    assert_equal [ "https://ruby.micutu.com/about" ], Nokogiri::XML(response.body).css("loc").map(&:text)
  end

  test "robots advertises the correct sitemap and excludes private sections" do
    get "/robots.txt"
    assert_response :success
    assert_includes response.body, "Disallow: /"
    assert_includes response.body, "Allow: /about"
    assert_includes response.body, "Sitemap: https://ruby.micutu.com/sitemap.xml"
  end
end
