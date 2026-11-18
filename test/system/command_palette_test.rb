require "application_system_test_case"

class CommandPaletteTest < ApplicationSystemTestCase
  test "keyboard palette finds a bookmark and jumps to pages" do
    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Good finds. Clear thoughts."

    find("body").send_keys([ :control, "k" ])
    assert_selector "dialog[open] input[role=combobox]"
    find("dialog[open] input[role=combobox]").send_keys("stat")
    assert_selector "[role=option][aria-selected=true]", text: "Stats"
    find("dialog[open] input[role=combobox]").send_keys(:enter)
    assert_selector "h1", text: "Stats"

    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 320, height: 800, deviceScaleFactor: 1, mobile: false)
    find("button[aria-label='Search bookmarks and actions']").click
    find("dialog[open] input[role=combobox]").send_keys("guides")
    assert_selector "[role=option] a[href='#{visit_bookmark_path(bookmarks(:one))}']"
    assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")
    find("dialog[open] input[role=combobox]").send_keys(:escape)
    assert_no_selector "dialog[open]"
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
