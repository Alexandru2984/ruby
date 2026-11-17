class LoginChallengesController < ApplicationController
  allow_unauthenticated_access
  before_action :set_challenge
  rate_limit to: 20, within: 1.minute, only: :create, with: -> { head :too_many_requests }

  def new
  end

  def create
    if @challenge.complete(params[:otp]) { |user| start_new_session_for(user, mfa_verified: true) }
      redirect_to after_authentication_url, status: :see_other
    else
      flash.now[:alert] = "Verification failed. Use a fresh code or a recovery code; too many attempts temporarily lock verification."
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    @challenge.destroy!
    session.delete(:pending_mfa)
    redirect_to new_session_path, status: :see_other
  end

  private
    def set_challenge
      @challenge = LoginChallenge.from_secret(session[:pending_mfa])
      unless @challenge
        session.delete(:pending_mfa)
        redirect_to new_session_path, alert: "Sign in again to continue."
      end
    end
end
