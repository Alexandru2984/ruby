require "application_system_test_case"

class TwoFactorFlowsTest < ApplicationSystemTestCase
  test "enrollment and recovery sign in work at mobile width" do
    user = users(:one)
    visit new_session_path
    fill_in "email_address", with: user.email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Good finds. Clear thoughts."
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 320, height: 900, deviceScaleFactor: 1, mobile: false)
    visit new_two_factor_path
    fill_in "Current password", with: "password"
    click_button "Continue to authenticator setup"
    assert_text "Connect your authenticator"
    assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")
    secret = user.reload.otp_setup_secret(user.otp_pending_session_id)
    fill_in "Authenticator code", with: ROTP::TOTP.new(secret).now
    click_button "Enable two-step sign-in"
    assert_text "Save your recovery codes"
    codes = all("#recovery-codes code").map(&:text)
    assert_equal 10, codes.size
    assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")
    click_on "I saved my recovery codes"
    assert_text "Enabled · 10 recovery codes remaining"
    assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")
    visit new_session_path
    find("summary[aria-label='Open navigation menu']").click
    click_on "Sign out", match: :first
    fill_in "email_address", with: user.email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Verify your sign-in"
    fill_in "Authenticator or recovery code", with: codes.first
    click_button "Verify sign-in"
    assert_text "Good finds. Clear thoughts."
    assert_equal 9, user.reload.otp_recovery_digests.size
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
