require "application_system_test_case"

# Test mode disables CSRF checks, which hid that `Referrer-Policy: no-referrer`
# makes real browsers send `Origin: null` on form posts, which Rails' origin
# check rejects. Exercise real form submissions with production protection on.
class BrowserForgeryProtectionTest < ApplicationSystemTestCase
  setup do
    @previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
  end

  teardown do
    ActionController::Base.allow_forgery_protection = @previous
  end

  test "browser form posts pass authenticity and origin checks" do
    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Good finds. Clear thoughts."

    visit new_bookmark_path
    fill_in "bookmark_url", with: "https://origin-check.example/"
    assert_field "bookmark_url", with: "https://origin-check.example/"
    click_button "Create Bookmark"
    assert_current_path %r{\A/bookmarks/\d+\z}
    assert_text "Bookmark was successfully created."
    assert users(:one).bookmarks.exists?(url: "https://origin-check.example/")
  end
end
