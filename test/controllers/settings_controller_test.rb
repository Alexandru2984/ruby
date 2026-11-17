require "test_helper"

class SettingsControllerTest < ActionDispatch::IntegrationTest
  test "requires authentication" do
    get settings_url
    assert_redirected_to new_session_url
  end

  test "shows account, bookmarklet and data sections" do
    sign_in_as users(:one)

    get settings_url
    assert_response :success
    assert_select "h2", "Account"
    assert_select "h2", "Bookmarklet"
    assert_select "h2", "API access"
    assert_select "a[href=?]", export_bookmarks_path(format: :html)
  end

  test "offers token generation when no token exists" do
    sign_in_as users(:one)

    get settings_url
    assert_select "form[action=?] input[type=submit]", api_tokens_path, value: "Generate API key"
  end
end
