class AccountPasswordsController < ApplicationController
  rate_limit to: 5, within: 3.minutes, by: -> { Current.user.id },
             with: -> { redirect_to settings_path, alert: "Try again later." }

  def update
    attributes = params.expect(account_password: [ :current_password, :password, :password_confirmation, :otp ])
    user = Current.user
    password = attributes.delete(:current_password)
    code = attributes.delete(:otp)
    if attributes[:password].blank?
      return redirect_to settings_path, alert: "New password cannot be blank.", status: :see_other
    end
    updated = false
    confirmed = user.confirm_sensitive_action(password: password, code: code, session_id: Current.session.id) do
      if user.reset_credentials(attributes)
        updated = true
        Current.session = nil
        start_new_session_for(user, mfa_verified: user.otp_enabled?)
      end
    end
    if !confirmed
      redirect_to settings_path, alert: "Current password or verification code is incorrect.", status: :see_other
    elsif updated
      redirect_to settings_path, notice: "Password updated. Other sessions and API access have been revoked.", status: :see_other
    else
      redirect_to settings_path, alert: user.errors.full_messages.to_sentence, status: :see_other
    end
  end
end
