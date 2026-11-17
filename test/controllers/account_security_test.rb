require "test_helper"

class AccountSecurityTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
    @current = Current.session
    @other = @user.sessions.create!(user_agent: "Other browser")
    @foreign = users(:two).sessions.create!
  end

  test "settings list own sessions only" do
    get settings_path
    assert_response :success
    assert_select "form[action=?]", account_session_path(@other)
    assert_select "form[action=?]", account_session_path(@foreign), count: 0
  end

  test "revoking a session cannot cross accounts" do
    delete account_session_path(@foreign)
    assert_response :not_found
    assert Session.exists?(@foreign.id)
    delete account_session_path(@other)
    assert_redirected_to settings_path
    assert_not Session.exists?(@other.id)
  end

  test "sign out other devices preserves this device and other users" do
    delete others_account_sessions_path
    assert_redirected_to settings_path
    assert Session.exists?(@current.id)
    assert_not Session.exists?(@other.id)
    assert Session.exists?(@foreign.id)
  end

  test "revoking current device clears authentication" do
    delete account_session_path(@current)
    assert_redirected_to new_session_path
    get settings_path
    assert_redirected_to new_session_path
  end

  test "expired signed cookie cannot authenticate" do
    @current.update!(created_at: 31.days.ago)
    get settings_path
    assert_redirected_to new_session_path
  end

  test "password change requires the current password and preserves credentials on failure" do
    api_key = issue_api_key(@user)
    digest = @user.password_digest
    patch account_password_path, params: { account_password: { current_password: "wrong", password: "new-password", password_confirmation: "new-password" } }
    assert_redirected_to settings_path
    assert_equal digest, @user.reload.password_digest
    assert ApiToken.authenticate(api_key)
    assert Session.exists?(@other.id)
  end

  test "valid password change rotates this session revokes others and API access" do
    api_key = issue_api_key(@user)
    patch account_password_path, params: { account_password: { current_password: "password", password: "new-password", password_confirmation: "new-password" } }
    assert_redirected_to settings_path
    assert @user.reload.authenticate("new-password")
    assert_nil ApiToken.authenticate(api_key)
    assert_empty @user.api_tokens
    assert_not Session.exists?(@current.id)
    assert_not Session.exists?(@other.id)
    assert Session.exists?(@foreign.id)
    assert_equal 1, @user.sessions.count
    get settings_path
    assert_response :success
  end

  test "blank or mismatched new passwords leave sessions untouched" do
    [ "", "new-password" ].each do |password|
      assert_no_difference("Session.count") do
        patch account_password_path, params: { account_password: { current_password: "password", password: password, password_confirmation: "different" } }
      end
      assert_redirected_to settings_path
    end
  end
end
