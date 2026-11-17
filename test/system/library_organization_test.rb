require "application_system_test_case"

class LibraryOrganizationFlowsTest < ApplicationSystemTestCase
  test "collections saved views and tag merging work on narrow screens" do
    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Good finds. Clear thoughts."
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 320, height: 900, deviceScaleFactor: 1, mobile: false)
    visit library_path
    click_on "New collection"
    fill_in "Collection name", with: "Study"
    fill_in "Description", with: "My private study collection"
    click_on "Create Collection"
    assert_text "Collection created."
    visit edit_bookmark_path(bookmarks(:one))
    select "Study", from: "Collection"
    fill_in "Tags", with: "ruby, rails"
    click_on "Update Bookmark"
    assert_text "Bookmark was successfully updated."
    visit bookmarks_path(collection_id: users(:one).collections.last.id, filter: "unread")
    click_on "Save current view"
    fill_in "View name", with: "Study later"
    click_on "Save view"
    assert_text "View saved."
    within("#views") { click_on "Study later" }
    assert_text "Rails Guides"
    assert_selector "#bookmarks-results"
    click_on "Mark read"
    assert_text "Nothing matches those filters."
    assert_selector "[data-selection-target='toggle'][disabled]", visible: :all
    visit library_path
    within("#tags") { first("a", text: "Rename or merge").click }
    fill_in "Tag name", with: "web"
    click_on "Save tag"
    assert_text "Tag updated."
    assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")
    [ library_path, new_collection_path, new_saved_search_path ].each do |path|
      visit path
      assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
