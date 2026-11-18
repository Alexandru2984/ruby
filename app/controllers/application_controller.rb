class ApplicationController < ActionController::Base
  before_action :protect_private_response
  include Pagy::Backend
  include Authentication

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  SENSITIVE_CONTROLLERS = %w[settings passwords shared_bookmarks shared_collections api_tokens two_factor login_challenges sessions registrations].freeze
  helper_method :signups_enabled?, :sensitive_page?
  content_security_policy do |policy|
    if sensitive_page?
      policy.script_src :self
      policy.connect_src :self
    end
  end

  rescue_from Pagy::VariableError do
    head :bad_request
  end

  private
    def sensitive_page?
      controller_name.in?(SENSITIVE_CONTROLLERS)
    end

    def protect_private_response
      response.headers["Cache-Control"] = "private, no-store"
      # same-origin, not no-referrer: with no-referrer browsers send
      # `Origin: null` on form posts and Rails' CSRF origin check rejects
      # every login and mutation. Cross-site requests still get no referrer.
      response.headers["Referrer-Policy"] = "same-origin"
      response.headers["X-Robots-Tag"] = "noindex, nofollow, noarchive"
    end

    # Self-hosters can close registration by setting DISABLE_SIGNUPS=1.
    def signups_enabled?
      ENV["DISABLE_SIGNUPS"].blank?
    end
end
