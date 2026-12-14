require "application_system_test_case"

class SnoozeFlowTest < ApplicationSystemTestCase
  setup do
    @bookmark = bookmarks(:one)
    @bookmark.update!(read_at: nil)
  end

  test "snooze from the phone menu, find it under Snoozed and wake it" do
    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Good finds. Clear thoughts."
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 360, height: 900, deviceScaleFactor: 1, mobile: false)
    visit bookmarks_path

    within("##{dom_id(@bookmark)}") do
      find("summary", text: "More").click
      within(".action-menu") do
        find("summary", text: "Snooze").click
        click_button "Next week"
      end
    end
    assert_text "Snoozed. It comes back next week"
    assert_no_selector "##{dom_id(@bookmark)}"
    assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")

    click_on "Snoozed · 1"
    within("##{dom_id(@bookmark)}") do
      assert_text "Snoozed · back in 7 days"
      find("summary", text: "More").click
      within(".action-menu") { click_button "Unsnooze" }
    end
    assert_text "Back in your reading list."
    assert_nil @bookmark.reload.snoozed_until
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "returning links wait at the top until dismissed" do
    @bookmark.update!(snoozed_until: 2.hours.ago)
    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Good finds. Clear thoughts."
    visit bookmarks_path

    within("#back-from-snooze") do
      assert_text "Back from snooze"
      assert_link @bookmark.display_title
      click_button "Mark read"
    end
    assert_text "Marked read."
    assert_no_selector "#back-from-snooze"
    assert @bookmark.reload.read?
  end

  test "archive and undo without leaving the list" do
    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Good finds. Clear thoughts."
    visit bookmarks_path(filter: "unread")
    within("##{dom_id(@bookmark)}") { click_button "Archive" }
    assert_text "Bookmark archived."
    assert_no_selector "##{dom_id(@bookmark)}"
    within("#notice") { click_button "Undo" }
    assert_text "Undone. The bookmark is back."
    assert_selector "##{dom_id(@bookmark)}"
    assert_current_path bookmarks_path(filter: "unread")
    assert_not @bookmark.reload.archived?
  end
end
