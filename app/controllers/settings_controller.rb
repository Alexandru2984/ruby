class SettingsController < ApplicationController
  def show
    @sessions = Current.user.sessions.active.order(created_at: :desc).limit(50)
  end
end
