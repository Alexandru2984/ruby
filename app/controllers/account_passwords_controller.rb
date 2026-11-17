class AccountPasswordsController < ApplicationController
  rate_limit to: 5, within: 3.minutes, by: -> { Current.user.id },
             with: -> { redirect_to settings_path, alert: "Try again later." }

  def update
    attributes = params.expect(account_password: [ :current_password, :password, :password_confirmation ])
    user = Current.user

    unless user.authenticate(attributes.delete(:current_password).to_s)
      return redirect_to settings_path, alert: "Current password is incorrect.", status: :see_other
    end

    if attributes[:password].blank?
      return redirect_to settings_path, alert: "New password cannot be blank.", status: :see_other
    end

    if user.reset_credentials(attributes)
      Current.session = nil
      start_new_session_for(user)
      redirect_to settings_path, notice: "Password updated. Other sessions and API access have been revoked.", status: :see_other
    else
      redirect_to settings_path, alert: user.errors.full_messages.to_sentence, status: :see_other
    end
  end
end
