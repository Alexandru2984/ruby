require "test_helper"

class ImportsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:one)
  end

  test "requires authentication" do
    sign_out

    get new_import_url
    assert_redirected_to new_session_url
  end

  test "should get new" do
    get new_import_url
    assert_response :success
  end

  test "imports an uploaded bookmarks file" do
    assert_difference("users(:one).bookmarks.count", 2) do
      post import_url, params: { file: fixture_file_upload("netscape_bookmarks.html", "text/html") }
    end

    assert_redirected_to bookmarks_url
    follow_redirect!
    assert_select "#notice", /Imported 2 bookmarks, skipped 1/
  end

  test "rejects a missing file" do
    assert_no_difference("Bookmark.count") do
      post import_url
    end

    assert_redirected_to new_import_url
  end

  test "previews a file as a dry run without saving anything" do
    file = json_upload([ { url: "https://preview.example/1", title: "Preview me", notes: "secret", read_at: 1.day.ago.iso8601 },
                         { url: bookmarks(:one).url } ])
    assert_no_difference [ "Bookmark.count", "Collection.count", "Tag.count" ] do
      post preview_import_url, params: { file: file }
    end
    assert_response :success
    assert_select "section[data-import-count='1'] h2", "Ready to import 1 bookmark"
    assert_select "dd", text: "1", count: 2
    assert_includes response.body, "1 with private notes"
    assert_includes response.body, "Preview me"
    assert_not_includes response.body, "<html"
  end

  test "preview explains unusable files" do
    post preview_import_url
    assert_response :unprocessable_entity
    assert_select "p[role=alert][data-import-count='-1']", /Choose a bookmarks file/

    post preview_import_url, params: { file: Rack::Test::UploadedFile.new(StringIO.new("{ broken"), "application/json", original_filename: "backup.json") }
    assert_response :unprocessable_entity
    assert_select "p[role=alert]", "This file is not valid JSON."
  end

  test "preview requires authentication" do
    sign_out
    post preview_import_url, params: { file: json_upload([ { url: "https://preview.example/1" } ]) }
    assert_redirected_to new_session_url
  end

  test "restores a JSON backup and reports invalid files" do
    assert_difference("users(:one).bookmarks.count", 1) do
      post import_url, params: { file: json_upload([ { url: "https://restore.example/x", favorite: true, collection: "Backups" } ]) }
    end
    assert_redirected_to bookmarks_url
    assert users(:one).bookmarks.find_by!(url: "https://restore.example/x").favorite?

    post import_url, params: { file: Rack::Test::UploadedFile.new(StringIO.new("[1, 2"), "application/json", original_filename: "x.json") }
    assert_redirected_to new_import_url
    assert_equal "This file is not valid JSON.", flash[:alert]
  end

  private
    def json_upload(entries)
      Rack::Test::UploadedFile.new(StringIO.new(entries.to_json), "application/json", original_filename: "bookmarks.json")
    end
end
