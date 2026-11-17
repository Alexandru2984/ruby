require "application_system_test_case"

class WorkspaceInteractionsTest < ApplicationSystemTestCase
  setup do
    @bookmark = bookmarks(:one)
    @bookmark.update!(description: "A useful resource worth keeping close.", notes: "My private reading notes", tag_list: "rails, development")
    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Good finds. Clear thoughts."
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "mobile navigation theme density and selection survive Turbo updates" do
    viewport(390)
    assert_no_overflow
    click_on "Select all on this page"
    assert_text "1 selected"
    find("button[title='Add to favorites']").click
    assert_text "1 selected"
    assert_selector "#library-counts a", text: /1\s+Favorites/
    assert_selector "input[name='ids[]']:checked", count: 1
    click_on "Compact view"
    assert_selector "[data-density='compact']"
    select "Dark", from: "Appearance"
    assert_selector "html[data-theme='dark']"
    find("summary", text: "Menu").click
    within("nav[aria-label='More navigation']") { click_on "Stats" }
    assert_text "Added in the last 6 months"
    assert_selector "html[data-theme='dark']"
    find("summary", text: "Menu").click
    within("nav[aria-label='More navigation']") { click_on "Library" }
    assert_selector "[data-density='compact']"
    select "Light", from: "Appearance"
    click_on "Compact view"
    assert_no_overflow
    page.save_screenshot(Rails.root.join("tmp/screenshots/library-mobile.png"))
    click_on "Mark read"
    click_on "Read", exact: true
    assert_text @bookmark.display_title
  end

  test "pages fit narrow phones tablets and desktop and keyboard search stays editable" do
    [ 320, 390, 768, 1440 ].each do |width|
      viewport(width)
      [ bookmarks_path, settings_path, stats_path, new_import_path, new_bookmark_path, about_path ].each do |path|
        visit path
        assert_no_overflow
      end
    end
    visit bookmarks_path
    find("body").send_keys("/")
    assert_equal "q", page.evaluate_script("document.activeElement.id")
    fill_in "q", with: "n"
    assert_current_path bookmarks_path
    find("h1").click
    find("body").send_keys("?")
    assert_selector "dialog[open]"
    find("button[aria-label='Close shortcuts']").click
    assert_no_selector "dialog[open]"
    page.save_screenshot(Rails.root.join("tmp/screenshots/library-desktop.png"))
  end

  private
    def viewport(width)
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: 900, deviceScaleFactor: 1, mobile: false)
    end

    def assert_no_overflow
      overflow = page.evaluate_script("Array.from(document.querySelectorAll('body *')).filter(node => node.getBoundingClientRect().right > innerWidth + 1).slice(0, 20).map(node => ({tag: node.tagName, id: node.id, css: String(node.className), right: node.getBoundingClientRect().right, width: node.getBoundingClientRect().width}))")
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "#{overflow.inspect} " + "Horizontal overflow on #{page.current_path} at #{page.evaluate_script('window.innerWidth')}px"
    end
end
