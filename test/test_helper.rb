ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require_relative "test_helpers/session_test_helper"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    def issue_api_key(user, **options)
      ApiToken.issue!(user: user, name: "Test integration", access: "read_write", **options).last
    end

    # Add more helper methods to be used by all tests here...
  end
end
