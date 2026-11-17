class PasswordsController < ApplicationController
  allow_unauthenticated_access
  before_action :set_user_by_token, only: %i[ edit update ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_password_path, alert: "Try again later." }
  rate_limit to: 10, within: 3.minutes, only: :update, name: "reset", with: -> { head :too_many_requests }

  def new
  end

  def create
    if user = User.find_by(email_address: params[:email_address])
      PasswordsMailer.reset(user).deliver_later
    end

    redirect_to new_session_path, notice: "Password reset instructions sent (if user with that email address exists)."
  end

  def edit
  end

  def update
    attributes = params.permit(:password, :password_confirmation)
    if attributes[:password].blank?
      return redirect_to edit_password_path(params[:token]), alert: "Password cannot be blank."
    end

    updated = @user.with_lock do
      # Recheck under the same lock as the password change: a concurrent reset
      # must invalidate this token before it can change credentials again.
      User.find_by_password_reset_token!(params[:token])
      @user.reset_credentials(attributes)
    end
    if updated
      reset_session
      cookies.delete(:session_id)
      redirect_to new_session_path, notice: "Password has been reset."
    else
      redirect_to edit_password_path(params[:token]), alert: @user.errors.full_messages.to_sentence
    end
  rescue ActiveSupport::MessageVerifier::InvalidSignature, ActiveRecord::RecordNotFound
    redirect_to new_password_path, alert: "Password reset link is invalid or has expired."
  end

  private
    def set_user_by_token
      @user = User.find_by_password_reset_token!(params[:token])
    rescue ActiveSupport::MessageVerifier::InvalidSignature, ActiveRecord::RecordNotFound
      redirect_to new_password_path, alert: "Password reset link is invalid or has expired."
    end
end
