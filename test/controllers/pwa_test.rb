require "test_helper"

class PwaTest < ActionDispatch::IntegrationTest
  test "manifest makes the app installable and a share target" do
    get pwa_manifest_path(format: :json)
    assert_response :success
    manifest = response.parsed_body
    assert_equal "standalone", manifest["display"]
    assert_equal({ "title" => "title", "text" => "text", "url" => "url" }, manifest.dig("share_target", "params"))
    assert_equal "/bookmarks/new", manifest.dig("share_target", "action")
    assert manifest["icons"].any? { |icon| icon["sizes"] == "512x512" && icon["purpose"] == "maskable" }
    manifest["icons"].each { |icon| assert File.file?(Rails.public_path.join(icon["src"].delete_prefix("/"))), icon["src"] }
  end

  test "service worker only caches the static offline page" do
    get pwa_service_worker_path(format: :js)
    assert_response :success
    assert_match "javascript", response.media_type
    assert_includes response.body, "/offline.html"
    assert_includes response.body, %(request.mode !== "navigate" || request.method !== "GET")
    assert_no_match(/cache\.put|addAll/, response.body)
    assert File.file?(Rails.public_path.join("offline.html"))
  end

  test "layout links the manifest and the share target requires sign in" do
    get about_path
    assert_select "link[rel=manifest][href='/manifest.json']"
    get new_bookmark_path(text: "https://shared.example/")
    assert_redirected_to new_session_path
  end
end
