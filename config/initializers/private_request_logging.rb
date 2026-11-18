require "action_controller/log_subscriber"

# Parameter filtering covers query/form data, but Rails also logs literal
# secret-bearing paths and redirect destinations. Keep response URLs intact.
module PrivateRequestPaths
  def filtered_path
    super.sub(%r{\A/(passwords|shared/collections|shared)/[^/?]+}, '/\1/[FILTERED]')
  end
end
ActionDispatch::Request.prepend(PrivateRequestPaths)

module PrivateRedirectLogging
  def redirect_to(_event)
    info { "Redirected to [FILTERED]" }
  end
end
ActionController::LogSubscriber.prepend(PrivateRedirectLogging)
