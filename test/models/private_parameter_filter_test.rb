require "test_helper"

class PrivateParameterFilterTest < ActiveSupport::TestCase
  test "request logs redact notes URLs search terms and credentials" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    values = {
      "bookmark" => { "url" => "https://example.com/?secret=private", "notes" => "Private thought" },
      "q" => "Private search", "notes" => "Private note", "token" => "private-token",
      "password" => "private-password", "url" => "https://example.com/private",
      "HTTP_AUTHORIZATION" => "Bearer private-token", "HTTP_COOKIE" => "private-cookie"
    }
    assert filter.filter(values).values.all? { |value| value == "[FILTERED]" }
  end

  test "secret paths are redacted only in their logging representation" do
    [ "/passwords/private-secret/edit", "/shared/private-secret.rss", "/shared/collections/private-secret", "/shared/collections/private-secret.rss?page=2" ].each do |path|
      request = ActionDispatch::Request.new(Rack::MockRequest.env_for(path))
      assert_not_includes request.filtered_path, "private-secret"
      assert_includes request.filtered_path, "[FILTERED]"
      assert_equal path.split("?").first, request.path
    end
  end

  test "redirect destinations are hidden without mutating instrumentation data" do
    output = StringIO.new
    logger = ActiveSupport::Logger.new(output)
    subscriber = ActionController::LogSubscriber.new
    subscriber.define_singleton_method(:logger) { logger }
    event = ActiveSupport::Notifications::Event.new("redirect_to.action_controller", 0, 1, "test", location: "https://example.com/private-secret")
    subscriber.redirect_to(event)
    assert_includes output.string, "[FILTERED]"
    assert_not_includes output.string, "private-secret"
    assert_equal "https://example.com/private-secret", event.payload[:location]
  end
end
