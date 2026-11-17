require "application_system_test_case"

class ApiCredentialsTest < ApplicationSystemTestCase
  test "generate read-only keys once rotate and revoke on a narrow screen" do
    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Good finds. Clear thoughts."
    visit settings_path
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 320, height: 900, deviceScaleFactor: 1, mobile: false)
    fill_in "Key name", with: "Phone reader"
    select "Read only", from: "Permissions"
    select "30 days", from: "Expires after"
    fill_in "api_token_current_password", with: "password"
    click_button "Generate API key"
    assert_text "Copy your API key"
    raw = find("#api-token").text
    assert ApiToken.authenticate(raw)
    overflow = page.evaluate_script("Array.from(document.querySelectorAll('body *')).filter(node => node.getBoundingClientRect().right > innerWidth + 1).slice(0, 20).map(node => ({tag: node.tagName, id: node.id, css: String(node.className), right: node.getBoundingClientRect().right, width: node.getBoundingClientRect().width}))")
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), overflow.inspect
    click_on "Done — return to settings"
    assert_text "Phone reader"
    assert_no_text raw
    find("summary", text: "Rotate key", exact_text: true).click
    key = users(:one).api_tokens.last
    fill_in "rotate-password-#{key.id}", with: "password"
    click_button "Rotate this key"
    fresh = find("#api-token").text
    assert_nil ApiToken.authenticate(raw)
    assert ApiToken.authenticate(fresh)
    click_on "Done — return to settings"
    # Turbo is disabled on this sensitive page; the native fallback must still ask.
    dismiss_confirm { click_button "Revoke key" }
    assert ApiToken.authenticate(fresh)
    accept_confirm { click_button "Revoke key" }
    assert_text "API key revoked."
    assert_nil ApiToken.authenticate(fresh)
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
