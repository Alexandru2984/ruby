require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = User.take }

  test "new" do
    get new_session_path
    assert_response :success
  end

  test "create with valid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_redirected_to root_path
    assert cookies[:session_id]
  end

  test "create with invalid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "wrong" }

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id]
  end

  test "destroy" do
    sign_in_as(User.take)

    delete session_path

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id]
  end
end

class SessionsControllerTest
  test "client Forwarded headers cannot override the proxy supplied client address" do
    post session_path, params: { email_address: @user.email_address, password: "password" },
         headers: { "X-Forwarded-For" => "8.8.8.8", "Forwarded" => "for=1.1.1.1;proto=http;host=evil.example" }
    assert_redirected_to root_path
    assert_equal "8.8.8.8", @user.sessions.order(:id).last.ip_address
  end
end
