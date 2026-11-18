require "test_helper"

class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  setup { @user = users(:one) }

  test "connects with an active session" do
    cookies.signed[:session_id] = @user.sessions.create!.id
    connect
    assert_equal @user, connection.current_user
  end

  test "rejects a missing or unknown session" do
    assert_reject_connection { connect }
    cookies.signed[:session_id] = 0
    assert_reject_connection { connect }
  end

  test "rejects an expired session" do
    cookies.signed[:session_id] = @user.sessions.create!(created_at: (Session::LIFETIME + 1.minute).ago).id
    assert_reject_connection { connect }
  end

  test "rejects a session still waiting for its second factor" do
    @user.update_columns(otp_enabled_at: 1.minute.ago)
    cookies.signed[:session_id] = @user.sessions.create!.id
    assert_reject_connection { connect }
  end
end
