require "test_helper"

class TwoFactorControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
  end

  def enroll
    old_session = Current.session
    secret = @user.begin_otp_setup!(old_session.id)
    codes = @user.enable_otp!(ROTP::TOTP.new(secret).now, session_id: old_session.id)
    sign_in_as @user
    [ secret, codes ]
  end

  test "enrollment reveals local QR and recovery codes only in immediate responses" do
    token = issue_api_key(@user)
    post two_factor_path, params: { current_password: "wrong" }
    assert_redirected_to settings_path
    assert_nil @user.reload.otp_pending_ciphertext
    post two_factor_path, params: { current_password: "password" }
    assert_response :created
    secret = @user.reload.otp_setup_secret(Current.session.id)
    assert_select "img[src^='data:image/svg+xml;base64,']"
    assert_select "meta[name='turbo-visit-control'][content='reload']"
    assert_select "body[data-turbo='false']"
    assert_not_includes session.to_hash.to_s, secret
    assert_not_includes flash.to_hash.to_s, secret
    old_id = Current.session.id
    post verify_two_factor_path, params: { otp: ROTP::TOTP.new(secret).now }
    assert_response :created
    codes = Nokogiri::HTML(response.body).css("#recovery-codes code").map(&:text)
    assert_equal 10, codes.size
    assert_not Session.exists?(old_id)
    assert Current.session.verified_for_two_factor?
    assert_nil ApiToken.authenticate(token)
    assert_not_includes session.to_hash.to_s, codes.first
    assert_not_includes flash.to_hash.to_s, codes.first
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_not_includes response.headers["Content-Security-Policy"].split(";").find { |p| p.include?("script-src") }, "https://"
    get settings_path
    assert_not_includes response.body, codes.first
    assert_not_includes response.body, secret
  end

  test "password alone grants only a pending challenge and code is single use" do
    _, codes = enroll
    delete session_path
    assert_no_difference("Session.count") do
      post session_path, params: { email_address: @user.email_address, password: "password" }
    end
    assert_redirected_to new_login_challenge_path
    raw = session[:pending_mfa]
    challenge = LoginChallenge.from_secret(raw)
    assert challenge
    get bookmarks_path
    assert_redirected_to new_login_challenge_path
    post login_challenge_path, params: { otp: "wrong" }
    assert_response :unprocessable_entity
    assert_equal 1, challenge.reload.attempts
    post login_challenge_path, params: { otp: codes.first }
    assert_redirected_to bookmarks_path
    assert Current.session.verified_for_two_factor?
    assert_nil session[:pending_mfa]
    assert_not challenge.complete(codes.first) { flunk "replayed challenge" }
    delete session_path
    post session_path, params: { email_address: @user.email_address, password: "password" }
    post login_challenge_path, params: { otp: codes.first }
    assert_response :unprocessable_entity
    get settings_path
    assert_redirected_to new_login_challenge_path
    post login_challenge_path, params: { otp: codes.second }
    assert_response :see_other
    assert Current.session
  end

  test "unverified database sessions are refused" do
    enroll
    unverified = @user.sessions.create!
    jar = ActionDispatch::TestRequest.create.cookie_jar
    jar.signed[:session_id] = unverified.id
    cookies["session_id"] = jar[:session_id]
    Current.reset
    get settings_path
    assert_redirected_to new_session_path
  end

  test "API issuance and rotation require another factor and failures are durable" do
    _, codes = enroll
    attributes = { name: "Extension", current_password: "password" }
    assert_no_difference("ApiToken.count") { post api_tokens_path, params: { api_token: attributes } }
    assert_equal 1, @user.reload.otp_failed_attempts
    post api_tokens_path, params: { api_token: attributes.merge(otp: codes.first) }
    assert_response :created
    key = @user.api_tokens.last
    original = Nokogiri::HTML(response.body).at_css("#api-token").text
    post rotate_api_token_path(key), params: { current_password: "password", otp: codes.first }
    assert_redirected_to settings_path
    assert ApiToken.authenticate(original)
    post rotate_api_token_path(key), params: { current_password: "password", otp: codes.second }
    assert_response :created
    assert_nil ApiToken.authenticate(original)
  end

  test "recovery replacement and disabling require proof and revoke existing access" do
    _, codes = enroll
    old = Current.session.id
    key = issue_api_key(@user)
    post recovery_two_factor_path, params: { current_password: "password", otp: codes.first }
    assert_response :created
    fresh = Nokogiri::HTML(response.body).css("#recovery-codes code").map(&:text)
    assert_not Session.exists?(old)
    assert_nil ApiToken.authenticate(key)
    assert_not @user.reload.with_lock { @user.consume_second_factor(codes.second) }
    delete two_factor_path, params: { current_password: "wrong", otp: fresh.first }
    assert @user.reload.otp_enabled?
    delete two_factor_path, params: { current_password: "password", otp: fresh.first }
    assert_redirected_to settings_path
    assert_not @user.reload.otp_enabled?
    assert_nil @user.otp_secret_ciphertext
    assert_empty @user.otp_recovery_digests
    assert_equal 1, @user.sessions.count
  end

  test "mail reset preserves MFA but invalidates keys sessions challenges and its reset token" do
    _, codes = enroll
    key = issue_api_key(@user)
    challenge, raw = LoginChallenge.issue!(@user, expected_password_digest: @user.password_digest)
    token = @user.password_reset_token
    put password_path(token), params: { password: "new-password", password_confirmation: "new-password" }
    assert_redirected_to new_session_path
    assert @user.reload.otp_enabled?
    assert_empty @user.sessions
    assert_nil ApiToken.authenticate(key)
    assert_nil LoginChallenge.from_secret(raw)
    put password_path(token), params: { password: "another-password", password_confirmation: "another-password" }
    assert_redirected_to new_password_path
    post session_path, params: { email_address: @user.email_address, password: "new-password" }
    assert_redirected_to new_login_challenge_path
    post login_challenge_path, params: { otp: codes.first }
    assert_response :see_other
  end

  test "account password change requires factor and keeps one verified session" do
    _, codes = enroll
    attributes = { current_password: "password", password: "new-password", password_confirmation: "new-password" }
    patch account_password_path, params: { account_password: attributes }
    assert @user.reload.authenticate("password")
    assert_equal 1, @user.otp_failed_attempts
    patch account_password_path, params: { account_password: attributes.merge(otp: codes.first) }
    assert @user.reload.authenticate("new-password")
    assert @user.otp_enabled?
    assert_equal 1, @user.sessions.count
    assert Current.session.verified_for_two_factor?
  end

  test "non HTML setup requests cannot mutate authentication" do
    post two_factor_path, params: { current_password: "password" }, as: :json
    assert_response :not_acceptable
    assert_nil @user.reload.otp_pending_ciphertext
  end
end
