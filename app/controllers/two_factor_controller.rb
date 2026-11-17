class TwoFactorController < ApplicationController
  class VerificationFailed < StandardError; end
  rate_limit to: 5, within: 3.minutes, except: :new, by: -> { Current.user.id }, with: -> { head :too_many_requests }
  before_action :require_html_response

  content_security_policy do |policy|
    policy.script_src :self
    policy.connect_src :self
  end

  def new
  end

  def create
    confirmed = Current.user.confirm_sensitive_action(password: params[:current_password], code: params[:otp], session_id: Current.session.id) do
      @setup_secret = Current.user.begin_otp_setup!(Current.session.id)
    end
    raise VerificationFailed unless confirmed
    prepare_setup
    render :setup, status: :created
  rescue VerificationFailed, ActiveRecord::RecordInvalid
    redirect_to settings_path, alert: "Confirm your current password to set up two-step sign-in.", status: :see_other
  end

  def verify
    user = Current.user
    @recovery_codes = user.enable_otp!(params[:otp], session_id: Current.session.id) do
      Current.session = nil
      start_new_session_for(user, mfa_verified: true)
    end
    if @recovery_codes
      render :recovery, status: :created
    else
      @setup_secret = user.otp_setup_secret(Current.session.id)
      if @setup_secret
        prepare_setup
        flash.now[:alert] = user.errors.full_messages.to_sentence
        render :setup, status: :unprocessable_entity
      else
        redirect_to new_two_factor_path, alert: "Setup expired. Start again.", status: :see_other
      end
    end
  end

  def destroy
    user = Current.user
    return redirect_to settings_path, status: :see_other unless user.otp_enabled?
    confirmed = user.confirm_sensitive_action(password: params[:current_password], code: params[:otp], session_id: Current.session.id) do
      user.disable_otp!
      Current.session = nil
      start_new_session_for(user)
    end
    raise VerificationFailed unless confirmed
    redirect_to settings_path, notice: "Two-step sign-in disabled. Other sessions and API keys were revoked.", status: :see_other
  rescue VerificationFailed
    redirect_to settings_path, alert: "Confirm your password and a fresh verification or recovery code.", status: :see_other
  end

  def recovery
    user = Current.user
    raise ActiveRecord::RecordNotFound unless user.otp_enabled?
    confirmed = user.confirm_sensitive_action(password: params[:current_password], code: params[:otp], session_id: Current.session.id) do
      @recovery_codes = user.regenerate_recovery_codes!
      Current.session = nil
      start_new_session_for(user, mfa_verified: true)
    end
    raise VerificationFailed unless confirmed
    render :recovery, status: :created
  rescue VerificationFailed
    redirect_to settings_path, alert: "Confirm your password and a fresh verification or recovery code.", status: :see_other
  end

  private
    def require_html_response
      head :not_acceptable unless request.format.html?
    end

    def prepare_setup
      @provisioning_uri = ROTP::TOTP.new(@setup_secret, issuer: "Bookmarks").provisioning_uri(Current.user.email_address)
    end
end
