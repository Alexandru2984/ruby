module Api
  module V1
    class BaseController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods
      include Pagy::Backend

      before_action :protect_private_response
      rate_limit to: 240, within: 1.minute, name: "ip", by: -> { request.remote_ip },
                 with: -> { render json: { error: "Rate limit exceeded" }, status: :too_many_requests }
      before_action :authenticate!
      rate_limit to: 120, within: 1.minute, name: "account", by: -> { current_user.id },
                 with: -> { render json: { error: "Rate limit exceeded" }, status: :too_many_requests }

      rescue_from Pagy::VariableError, ActionController::ParameterMissing do
        render json: { error: "Invalid parameters" }, status: :bad_request
      end

      rescue_from ActiveRecord::RecordNotFound do
        render json: { error: "Not found" }, status: :not_found
      end

      private
        attr_reader :current_user

        def protect_private_response
          response.headers["Cache-Control"] = "private, no-store"
          response.headers["X-Robots-Tag"] = "noindex, nofollow, noarchive"
        end

        def authenticate!
          @current_user = authenticate_with_http_token do |token, _options|
            User.find_by(api_token: token) if token.present?
          end

          return if @current_user

          response.headers["WWW-Authenticate"] = %(Bearer realm="Bookmarks API")
          render json: { error: "Unauthorized" }, status: :unauthorized
        end
    end
  end
end
