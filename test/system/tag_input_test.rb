require "application_system_test_case"

class TagInputTest < ApplicationSystemTestCase
  setup do
    user = users(:one)
    { "https://example.com/a" => "rails, ruby", "https://example.com/b" => "rails, reading", "https://example.com/c" => "rails" }.each do |url, tags|
      user.bookmarks.create!(url: url, title: url, tag_list: tags)
    end
  end

  test "suggests tags as you type and toggles the most used ones" do
    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_button "Sign in"
    assert_text "Good finds. Clear thoughts."
    visit new_bookmark_path

    field = find_field("Tags")
    field.send_keys "re"
    within("#tag-suggestions") { assert_selector "[role=option]", text: "reading" }
    assert_equal "true", field["aria-expanded"]
    field.send_keys :down, :enter
    assert_equal "reading, ", field.value
    assert_selector "#tag-suggestions", visible: :hidden

    # "rails" is the most used tag, so its chip is first; tapping it again removes it.
    chips = all(".tag-chip")
    assert_equal "#rails", chips.first.text
    chips.first.click
    assert_equal "reading, rails", field.value
    assert_equal "true", chips.first["aria-pressed"]
    chips.first.click
    assert_equal "reading", field.value

    field.send_keys ", ru"
    find("#tag-suggestions [role=option]", text: "ruby").click
    assert_equal "reading, ruby, ", field.value

    fill_in "Link", with: "https://example.com/tagged"
    click_on "Create Bookmark"
    assert_text "Bookmark was successfully created."
    assert_equal %w[reading ruby], users(:one).bookmarks.find_by!(url: "https://example.com/tagged").tags.map(&:name).sort
  end
end
