class AccountSessionsController < ApplicationController
  def destroy
    selected = Current.user.sessions.find(params.expect(:id))
    if selected.id == Current.session.id
      terminate_session
      redirect_to new_session_path, status: :see_other, notice: "Signed out of this device."
    else
      selected.destroy!
      redirect_to settings_path, status: :see_other, notice: "Session revoked."
    end
  end

  def others
    Current.user.sessions.where.not(id: Current.session.id).destroy_all
    redirect_to settings_path, status: :see_other, notice: "Other devices have been signed out."
  end
end
