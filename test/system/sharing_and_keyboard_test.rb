require "application_system_test_case"

class SharingAndKeyboardTest < ApplicationSystemTestCase
  setup do
    @user = users(:one)
    @collection = @user.collections.create!(name: "Weekend reads", description: "For slow mornings")
    bookmarks(:one).update!(collection: @collection, notes: "PRIVATE-SYSTEM-NOTE")
    @user.bookmarks.create!(url: "https://second-for-keyboard.example/", title: "Second for keyboard")
  end

  def sign_in
    visit new_session_path
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Good finds. Clear thoughts."
  end

  test "j and k move between bookmarks" do
    sign_in
    titles = all(".bookmark-card h2 a").map(&:text)
    assert_operator titles.size, :>=, 2
    focused = -> { page.evaluate_script("document.activeElement.textContent.trim()") }
    press = ->(key) { page.driver.browser.action.send_keys(key).perform }
    press.call("j")
    assert_equal titles[0], focused.call
    press.call("j")
    assert_equal titles[1], focused.call
    press.call("k")
    assert_equal titles[0], focused.call
  end

  test "a collection can be shared with a secret link and made private again on a phone" do
    sign_in
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 320, height: 900, deviceScaleFactor: 1, mobile: false)
    visit library_path
    within("#collection_#{@collection.id}") do
      find("summary", text: "Share with a link").click
      click_button "Create secret link"
    end
    assert_text "Anyone with the link can now view"
    link = find("#share_url_collection_#{@collection.id}").value
    assert_match %r{/shared/collections/[A-Za-z0-9]{32}\z}, link
    assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")

    visit URI(link).path
    assert_selector "h1", text: "Weekend reads"
    assert_text bookmarks(:one).display_title
    assert_no_text "PRIVATE-SYSTEM-NOTE"
    assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")

    visit library_path
    within("#collection_#{@collection.id}") { click_button "Stop sharing" }
    assert_text "is private again"
    visit URI(link).path
    assert_no_selector "h1", text: "Weekend reads"
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
