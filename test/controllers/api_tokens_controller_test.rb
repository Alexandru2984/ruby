require "test_helper"

class ApiTokensControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
    @attributes = { name: "My extension", access: "read", lifetime: "30", current_password: "password" }
  end

  test "creation reveals a key only in the immediate response and keeps it out of session flash and settings" do
    assert_difference("ApiToken.count", 1) { post api_tokens_path, params: { api_token: @attributes } }
    assert_response :created
    raw = Nokogiri::HTML(response.body).at_css("#api-token").text
    assert ApiToken.authenticate(raw)
    assert_not_includes session.to_hash.to_s, raw
    assert_not_includes flash.to_hash.to_s, raw
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_select "script[src='https://analytics.micutu.com/script.js']", count: 0
    script_policy = response.headers["Content-Security-Policy"].split(";").find { |part| part.include?("script-src") }
    assert_not_includes script_policy, "https://"
    get settings_path
    assert_response :success
    assert_not_includes response.body, raw
    assert_includes response.body, raw.last(4)
    get api_token_path(@user.api_tokens.last)
    assert_response :not_found
  end

  test "issuing or rotating requires current password confirmation" do
    assert_no_difference("ApiToken.count") do
      post api_tokens_path, params: { api_token: @attributes.merge(current_password: "wrong") }
    end
    assert_redirected_to settings_path
    key, raw = ApiToken.issue!(user: @user, name: "Original")
    post rotate_api_token_path(key), params: { current_password: "wrong" }
    assert_redirected_to settings_path
    assert_equal key, ApiToken.authenticate(raw)
  end

  test "rotation revokes the previous secret and displays the replacement once" do
    key, old = ApiToken.issue!(user: @user, name: "Original")
    post rotate_api_token_path(key), params: { current_password: "password" }
    assert_response :created
    fresh = Nokogiri::HTML(response.body).at_css("#api-token").text
    assert_nil ApiToken.authenticate(old)
    assert_equal key, ApiToken.authenticate(fresh)
  end

  test "management is owner scoped" do
    key, raw = ApiToken.issue!(user: users(:two), name: "Other account")
    assert_no_difference("ApiToken.count") { delete api_token_path(key) }
    assert_response :not_found
    post rotate_api_token_path(key), params: { current_password: "password" }
    assert_response :not_found
    assert_equal key, ApiToken.authenticate(raw)
  end

  test "individual and account revocation take effect immediately" do
    one, first = ApiToken.issue!(user: @user, name: "One")
    second = issue_api_key(@user)
    foreign = issue_api_key(users(:two))
    delete api_token_path(one)
    assert_redirected_to settings_path
    assert_nil ApiToken.authenticate(first)
    assert ApiToken.authenticate(second)
    delete all_api_tokens_path
    assert_redirected_to settings_path
    assert_nil ApiToken.authenticate(second)
    assert ApiToken.authenticate(foreign)
  end

  test "invalid permissions and lifetimes cannot mint credentials" do
    [ { access: "admin" }, { lifetime: "-100" }, { name: "" } ].each do |attributes|
      assert_no_difference("ApiToken.count") do
        post api_tokens_path, params: { api_token: @attributes.merge(attributes) }
      end
      assert_redirected_to settings_path
    end
  end

  test "revoked sessions cannot issue durable API access" do
    Current.session.destroy!
    assert_no_difference("ApiToken.count") { post api_tokens_path, params: { api_token: @attributes } }
    assert_redirected_to new_session_path
  end

  test "an old revoke form only revokes the migrated key" do
    key, old = ApiToken.issue!(user: @user, name: "Migrated")
    key.update!(legacy: true)
    fresh = issue_api_key(@user)
    delete legacy_api_token_path
    assert_redirected_to settings_path
    assert_nil ApiToken.authenticate(old)
    assert ApiToken.authenticate(fresh)
  end

  test "one-time key pages only accept browser HTML requests" do
    assert_no_difference("ApiToken.count") do
      post api_tokens_path, params: { api_token: @attributes }, as: :json
    end
    assert_response :not_acceptable
  end
end
