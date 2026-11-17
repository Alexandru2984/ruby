class ApiTokensController < ApplicationController
  class UnconfirmedPassword < StandardError; end

  rate_limit to: 5, within: 3.minutes, only: %i[ create rotate ], by: -> { Current.user.id },
             with: -> { redirect_to settings_path, alert: "Try again later.", status: :see_other }

  before_action :require_html_response, only: %i[ create rotate ]

  content_security_policy do |policy|
    policy.script_src :self
    policy.connect_src :self
  end

  def create
    attributes = params.expect(api_token: [ :name, :access, :lifetime, :current_password, :otp ])
    with_password_confirmation(attributes[:current_password], attributes[:otp]) do
      @api_token, @plaintext_token = ApiToken.issue!(user: Current.user, name: attributes[:name],
        access: attributes.fetch(:access, "read"), lifetime: attributes.fetch(:lifetime, "90"))
    end
    render :created, status: :created
  rescue ActiveRecord::RecordInvalid => error
    redirect_to settings_path, alert: error.record.errors.full_messages.to_sentence, status: :see_other
  rescue UnconfirmedPassword
    redirect_to settings_path, alert: "Confirm your current password and, if enabled, a fresh verification code.", status: :see_other
  end

  def rotate
    @api_token = Current.user.api_tokens.find(params.expect(:id))
    with_password_confirmation(params[:current_password], params[:otp]) { @plaintext_token = @api_token.rotate! }
    render :created, status: :created
  rescue ActiveRecord::RecordInvalid => error
    redirect_to settings_path, alert: error.record.errors.full_messages.to_sentence, status: :see_other
  rescue UnconfirmedPassword
    redirect_to settings_path, alert: "Confirm your current password and, if enabled, a fresh verification code.", status: :see_other
  end

  def destroy
    Current.user.api_tokens.find(params.expect(:id)).destroy!
    redirect_to settings_path, notice: "API key revoked.", status: :see_other
  end

  def destroy_all
    Current.user.with_lock { Current.user.api_tokens.delete_all }
    redirect_to settings_path, notice: "All API keys revoked.", status: :see_other
  end

  def destroy_legacy
    Current.user.with_lock { Current.user.api_tokens.where(legacy: true).delete_all }
    redirect_to settings_path, notice: "Previous API key revoked. Other keys are unchanged.", status: :see_other
  end

  private
    def require_html_response
      head :not_acceptable unless request.format.html?
    end

    def with_password_confirmation(password, code)
      confirmed = Current.user.confirm_sensitive_action(password: password, code: code, session_id: Current.session.id) { yield }
      raise UnconfirmedPassword unless confirmed
    end
end
