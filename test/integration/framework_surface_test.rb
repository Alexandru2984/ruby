require "test_helper"

# Frameworks the app does not use must not leave reachable endpoints behind.
class FrameworkSurfaceTest < ActionDispatch::IntegrationTest
  test "file upload and inbound email endpoints do not exist" do
    %w[
      /rails/active_storage/direct_uploads
      /rails/action_mailbox/relay/inbound_emails
      /rails/conductor/action_mailbox/inbound_emails/sources
    ].each do |path|
      post path
      assert_response :not_found, path
    end
    get "/rails/active_storage/disk/key/file.txt"
    assert_response :not_found
    assert_not defined?(ActiveStorage), "Active Storage is loaded"
    assert_not defined?(ActionMailbox), "Action Mailbox is loaded"
  end

  test "no websocket endpoint is mounted" do
    paths = Rails.application.routes.routes.map { |route| route.path.spec.to_s }
    assert_not paths.any? { |path| path.start_with?("/cable") }, paths.grep(/cable/).inspect
  end
end
