module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private
    def authenticated?
      resume_session
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    def find_session_by_cookie
      if cookies.signed[:session_id]
        candidate = Session.active.includes(:user).find_by(id: cookies.signed[:session_id])
        candidate if candidate&.verified_for_two_factor?
      end
    end

    def request_authentication
      session[:return_to_after_authenticating] = request.fullpath if request.get? || request.head?
      redirect_to(session[:pending_mfa] ? new_login_challenge_path : new_session_path)
    end

    def after_authentication_url
      destination = session.delete(:return_to_after_authenticating)
      destination&.start_with?("/") && !destination.start_with?("//") ? destination : root_url
    end

    def start_new_session_for(user, mfa_verified: false)
      raise "Second factor verification required" if user.otp_enabled? && !mfa_verified
      destination = session.delete(:return_to_after_authenticating)
      reset_session
      session[:return_to_after_authenticating] = destination if destination
      Current.session&.destroy!
      user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip, mfa_verified_at: mfa_verified ? Time.current : nil).tap do |session|
        Current.session = session
        cookies.signed[:session_id] = { value: session.id, expires: Session::LIFETIME.from_now, httponly: true, same_site: :lax, secure: Rails.env.production? }
      end
    end

    def terminate_session
      Current.session.destroy
      Current.session = nil
      reset_session
      cookies.delete(:session_id)
    end
end
