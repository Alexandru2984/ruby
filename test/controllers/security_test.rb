require "test_helper"

class SecurityTest < ActionDispatch::IntegrationTest
  test "private pages prevent storage, indexing, referrer leaks and inline scripts" do
    sign_in_as users(:one)
    get settings_path
    assert_response :success
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_equal "same-origin", response.headers["Referrer-Policy"]
    assert_includes response.headers["X-Robots-Tag"], "noindex"
    script_policy = response.headers["Content-Security-Policy"].split(";").find { |rule| rule.include?("script-src") }
    assert_includes script_policy, "'nonce-"
    assert_not_includes script_policy, "'unsafe-inline'"
    assert_select "script[src='https://analytics.micutu.com/script.js']", count: 0
    assert_select "[onclick], [onerror]", count: 0
  end

  test "API responses cannot be cached even for invalid credentials" do
    get api_v1_bookmarks_path, as: :json
    assert_response :unauthorized
    assert_includes response.headers["Cache-Control"], "no-store"
  end

  test "blank reset cannot revoke sessions or change credentials" do
    user = users(:one)
    api_key = issue_api_key(user)
    user.sessions.create!
    token = user.password_reset_token
    digest = user.password_digest
    [ {}, { password: "", password_confirmation: "" } ].each do |attributes|
      assert_no_difference("Session.count") { patch password_path(token), params: attributes }
      assert_redirected_to edit_password_path(token)
      assert_equal digest, user.reload.password_digest
      assert ApiToken.authenticate(api_key)
    end
  end

  test "successful reset revokes all sessions and the API credential" do
    user = users(:one)
    api_key = issue_api_key(user)
    user.sessions.create!
    token = user.password_reset_token
    patch password_path(token), params: { password: "new-password", password_confirmation: "new-password" }
    assert_redirected_to new_session_path
    assert_empty user.sessions.reload
    assert_nil ApiToken.authenticate(api_key)
    assert_empty user.api_tokens
    get edit_password_path(token)
    assert_redirected_to new_password_path
  end

  test "bulk rejects oversized and malformed selection without changes" do
    sign_in_as users(:one)
    [ [ bookmarks(:one).id ] * 101, { bad: bookmarks(:one).id } ].each do |ids|
      assert_no_difference("Bookmark.count") do
        post bulk_bookmarks_path, params: { bulk_action: "delete", ids: ids }
      end
      assert_redirected_to bookmarks_path
    end
  end

  test "malformed pagination returns a client error" do
    sign_in_as users(:one)
    get bookmarks_path(page: "invalid")
    assert_response :bad_request
    user = users(:one)
    api_key = issue_api_key(user)
    token = api_key
    get api_v1_bookmarks_path(page: "invalid"), headers: { Authorization: "Bearer #{token}" }, as: :json
    assert_response :bad_request
  end
end

class SecurityTest
  test "browser mutations reject requests without CSRF tokens" do
    original = ApplicationController.allow_forgery_protection
    ApplicationController.allow_forgery_protection = true
    sign_in_as users(:one)
    assert_no_difference("Bookmark.count") do
      post bulk_bookmarks_path, params: { ids: [ bookmarks(:one).id ], bulk_action: "delete" }
    end
    assert_response :unprocessable_entity
    assert_not bookmarks(:one).reload.favorite?
  ensure
    ApplicationController.allow_forgery_protection = original
  end
end
