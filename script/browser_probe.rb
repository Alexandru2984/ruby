# Real-browser check after a release: submits the sign-in form with an
# unknown account and expects the normal "wrong credentials" response.
# Catches what server-side smoke tests cannot see (Origin/CSRF/CSP/Turbo).
#   bundle exec ruby script/browser_probe.rb https://ruby.micutu.com
require "selenium-webdriver"

base = ARGV.fetch(0)
options = Selenium::WebDriver::Chrome::Options.new(args: %w[--headless=new --no-sandbox --disable-dev-shm-usage])
driver = Selenium::WebDriver.for(:chrome, options: options)
begin
  driver.navigate.to "#{base}/session/new"
  driver.find_element(name: "email_address").send_keys("release-probe@example.invalid")
  driver.find_element(name: "password").send_keys("not-a-real-password")
  driver.find_element(css: "form [type=submit]").click
  Selenium::WebDriver::Wait.new(timeout: 10).until { driver.execute_script("return document.readyState") == "complete" }
  body = driver.find_element(tag_name: "body").text
  errors = driver.logs.get(:browser).select { |entry| entry.level == "SEVERE" }.map(&:message) rescue []
  abort "browser probe: sign-in form was rejected: #{body[0, 120].inspect}" unless body.include?("Try another email address or password")
  abort "browser probe: console errors: #{errors.join(' | ')}" if errors.any?
  puts "browser probe passed: real form submission accepted, no console errors"
ensure
  driver&.quit
end
