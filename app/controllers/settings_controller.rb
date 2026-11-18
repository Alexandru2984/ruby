class SettingsController < ApplicationController
  def show
    @sessions = Current.user.sessions.active.order(created_at: :desc).limit(50).to_a
    @sessions.unshift(Current.session) unless @sessions.include?(Current.session)
    @api_tokens = Current.user.api_tokens.order(Arel.sql("expires_at IS NOT NULL"), expires_at: :desc, created_at: :desc).limit(50)
  end
end
