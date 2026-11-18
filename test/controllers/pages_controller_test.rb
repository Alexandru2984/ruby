require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest
  test "public product page has canonical metadata without exposing a library" do
    user = users(:one)
    token = issue_api_key(user)
    get about_path
    assert_response :success
    assert_equal "index, follow", response.headers["X-Robots-Tag"]
    assert_select "h1", /Keep the good parts/
    assert_select "link[rel='canonical'][href=?]", "https://ruby.micutu.com/"
    assert_select "meta[property='og:title']"
    assert_not_includes response.body, bookmarks(:one).title
    assert_not_includes response.body, token
  end

  test "sitemap lists only the public home page" do
    get sitemap_path
    assert_response :success
    assert_equal [ "https://ruby.micutu.com/" ], Nokogiri::XML(response.body).css("loc").map(&:text)
  end

  test "robots advertises the correct sitemap and excludes private sections" do
    get "/robots.txt"
    assert_response :success
    assert_includes response.body, "Disallow: /"
    assert_includes response.body, "Allow: /about"
    assert_includes response.body, "Allow: /$"
    assert_includes response.body, "Sitemap: https://ruby.micutu.com/sitemap.xml"
  end

  test "visitors get the indexable landing page at the root" do
    get root_url
    assert_response :success
    assert_equal "index, follow", response.headers["X-Robots-Tag"]
    assert_select "h1", /Keep the good parts/
    assert_select "a[href=?]", new_registration_path
  end

  test "members go to their library at the root and stale cookies still ask to sign in" do
    sign_in_as users(:one)
    get root_url
    assert_response :success
    assert_select "h1", "Your library"
    assert_match "noindex", response.headers["X-Robots-Tag"]

    Current.session.destroy!
    get root_url
    assert_redirected_to new_session_url
  end

  test "landing page carries social cards and valid structured data" do
    get root_url
    assert_select "meta[property='og:image'][content=?]", "https://ruby.micutu.com/og-image.png"
    assert_select "meta[name='twitter:card'][content='summary_large_image']"
    assert Rails.public_path.join("og-image.png").file?
    data = JSON.parse(css_select("script[type='application/ld+json']").first.text)
    types = data["@graph"].map { |node| node["@type"] }
    assert_equal %w[WebSite WebApplication FAQPage], types
    questions = data["@graph"].last["mainEntity"].map { |entry| entry["name"] }
    questions.each { |question| assert_select "details summary", text: /#{Regexp.escape(question)}/ }
  end
end
