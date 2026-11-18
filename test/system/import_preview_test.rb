require "application_system_test_case"

class ImportPreviewTest < ApplicationSystemTestCase
  test "choosing a backup previews it and the button names the count" do
    file = Rails.root.join("tmp", "restore-#{SecureRandom.hex(4)}.json")
    file.write([
      { url: "https://restore.example/1", title: "Restored one", notes: "kept private", favorite: true, collection: "Recovered" },
      { url: "https://restore.example/2", title: "Restored two", read_at: 1.day.ago.iso8601 },
      { url: bookmarks(:one).url, title: "Already here" }
    ].to_json)

    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Good finds. Clear thoughts."
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 360, height: 900, deviceScaleFactor: 1, mobile: false)
    visit new_import_path

    attach_file "Bookmarks file (HTML or JSON, up to 5 MB)", file
    assert_text "Ready to import 2 bookmarks"
    assert_text "Restores 1 with private notes, 1 read, and 1 favorite."
    assert_text "Creates 1 collection: Recovered."
    assert_no_difference -> { users(:one).bookmarks.count } do
      assert_button "Import 2 bookmarks"
    end
    assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth")

    click_button "Import 2 bookmarks"
    assert_text "Imported 2 bookmarks, skipped 1."
    assert users(:one).bookmarks.find_by!(url: "https://restore.example/1").favorite?
  ensure
    file&.delete if file&.exist?
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
