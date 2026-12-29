require "test_helper"
require "capybara/selenium/driver"

# Chrome 158+ rejects Capybara 3.40's `Storage.clearDataForOrigin` reset call
# with the wildcard origin "*", which turns every system test teardown into an
# error. Clear cookies browser-wide and storage for the test server's origin.
module ChromeStorageResetCompatibility
  private
    def execute_cdp(cmd, params = {})
      return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

      super("Network.clearBrowserCookies")
      origin = Capybara.current_session.server&.base_url
      super(cmd, params.merge(origin: origin)) if origin
      nil
    end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeStorageResetCompatibility)

# When the page replaces an element while it is being read, ChromeDriver reports an unknown error
# instead of a stale element. Capybara looks the element up again only for the latter.
module ReplacedNodeIsStale
  protected
    def catch_error?(error, errors = nil)
      super || (error.is_a?(Selenium::WebDriver::Error::UnknownError) && error.message.include?("does not belong to the document"))
    end
end
Capybara::Node::Base.prepend(ReplacedNodeIsStale)

# A click on an element that is still moving can miss it.
Capybara.disable_animation = true

# The full CI runs browser tests right after the parallel unit suite; give
# page transitions more headroom than Capybara's 2 s default on a busy host.
Capybara.default_max_wait_time = 5

# Running a single file (bin/rails test:system test/system/x_test.rb) skips
# test:prepare; without the stylesheet the responsive assertions fail in
# confusing ways.
unless Rails.root.join("app/assets/builds/tailwind.css").file?
  abort "app/assets/builds/tailwind.css is missing. Run bin/rails tailwindcss:build first."
end

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ] do |options|
    options.add_argument("--no-sandbox") if ENV["CHROME_NO_SANDBOX"] == "1"
    options.add_argument("--disable-dev-shm-usage")
  end
end
