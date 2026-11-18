require "test_helper"

class UndoHelperTest < ActionView::TestCase
  include ApplicationHelper

  test "only known reversals of a numeric id become undo paths" do
    assert_equal "/bookmarks/7/unarchive", undo_path({ action: "unarchive", id: 7 })
    assert_equal "/bookmarks/7/unsnooze", undo_path({ "action" => "unsnooze", "id" => "7" })
    assert_nil undo_path({ "action" => "destroy", "id" => 7 })
    assert_nil undo_path({ "action" => "unarchive", "id" => "7; drop" })
    assert_nil undo_path({ "action" => "unarchive", "id" => "//evil.example" })
    assert_nil undo_path("unarchive")
    assert_nil undo_path(nil)
  end
end
