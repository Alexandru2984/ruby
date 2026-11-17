class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_path, alert: "Try again later." }
  before_action :redirect_if_authenticated, only: :new

  def new
  end

  def create
    if user = User.authenticate_by(params.permit(:email_address, :password))
      expected_digest = user.password_digest
      user.with_lock do
        unless ActiveSupport::SecurityUtils.secure_compare(user.password_digest, expected_digest)
          raise ActiveRecord::RecordNotFound
        end
        if user.otp_enabled?
          _challenge, raw = LoginChallenge.issue!(user, expected_password_digest: expected_digest)
          destination = session.delete(:return_to_after_authenticating)
          resume_session&.destroy!
          Current.session = nil
          reset_session
          cookies.delete(:session_id)
          session[:return_to_after_authenticating] = destination if destination
          session[:pending_mfa] = raw
          redirect_to new_login_challenge_path, status: :see_other
        else
          start_new_session_for user
          redirect_to after_authentication_url
        end
      end
    else
      redirect_to new_session_path, alert: "Try another email address or password."
    end
  rescue ActiveRecord::RecordNotFound
    redirect_to new_session_path, alert: "Sign in again to continue."
  end

  def destroy
    terminate_session
    redirect_to new_session_path, status: :see_other
  end

  private
    def redirect_if_authenticated
      redirect_to root_path if authenticated?
    end
end
