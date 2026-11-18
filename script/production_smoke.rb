# Run only in a release-check namespace with a cloned storage directory.
# Never set this marker in the live production storage directory.
abort "An isolated storage copy is required" unless ENV["BOOKMARKS_ISOLATED_SMOKE"] == "1" && Rails.root.join("storage/.release-check").file?

proof_file = Rails.root.join("storage/.legacy-api-digests.json")
if proof_file.file?
  JSON.parse(proof_file.read).each do |proof|
    unless ApiToken.active.exists?(user_id: proof.fetch("user_id"), token_digest: proof.fetch("digest"), access: "read_write", legacy: true, expires_at: nil)
      raise "Legacy API key migration changed an existing credential"
    end
  end
  unless ActiveRecord::Base.connection.select_value("SELECT COUNT(*) FROM users WHERE api_token IS NOT NULL").zero?
    raise "Legacy plaintext API credentials remain"
  end
  puts "Legacy API key digest compatibility and plaintext cleanup verified."
end

password = SecureRandom.base64(24)
user = User.create!(email_address: "release-check-#{SecureRandom.hex(8)}@example.test", password: password)
client = ActionDispatch::Integration::Session.new(Rails.application)
client.host!(ENV.fetch("APP_HOST", "ruby.micutu.com"))
client.https!

check = ->(condition, message) { raise message unless condition }
# Per-form tokens are bound to the action and the (possibly overridden) method.
csrf = ->(action, method = nil) do
  form = Nokogiri::HTML(client.response.body).css("form[action]").find do |node|
    URI.parse(node["action"]).path == action &&
      (method.nil? || (node.at_css("input[name='_method']")&.[]("value") || node["method"]).to_s.casecmp?(method))
  end
  form&.at_css("input[name='authenticity_token']")&.[]("value") || raise("Missing CSRF form: #{action}")
end

client.get("/session/new")
check.call(client.response.status == 200, "Login page failed")
check.call(client.response.headers["Set-Cookie"].to_s.downcase.include?("secure"), "Session cookie is not Secure")
client.post("/session", params: { email_address: user.email_address, password: password, authenticity_token: csrf.call("/session") })
check.call(client.response.redirect?, "Login failed")

[ "/bookmarks", "/stats", "/settings", "/import/new", "/bookmarks/new", "/about" ].each do |path|
  client.get(path)
  check.call(client.response.status == 200, "Page failed: #{path}")
  check.call(client.response.headers["Cache-Control"].include?("no-store"), "Page permits private caching: #{path}")
end

client.get("/bookmarks/new")
client.post("/bookmarks", params: { authenticity_token: csrf.call("/bookmarks"), bookmark: { url: "https://example.com/release-#{SecureRandom.hex(6)}", title: "Release verification", notes: "PRIVATE-RELEASE-NOTE", tag_list: "release-check" } })
check.call(client.response.redirect?, "Save failed")
bookmark = user.bookmarks.last || raise("Bookmark missing")

client.get("/bookmarks/#{bookmark.id}")
check.call(client.response.status == 200 && client.response.body.include?("PRIVATE-RELEASE-NOTE"), "Private notes failed")
client.patch("/bookmarks/#{bookmark.id}/toggle_read", params: { authenticity_token: csrf.call("/bookmarks/#{bookmark.id}/toggle_read") })
check.call(client.response.redirect? && bookmark.reload.read?, "Reading action failed")

client.get("/bookmarks")
snooze_path = "/bookmarks/#{bookmark.id}/snooze"
client.patch(snooze_path, params: { for: "1d", authenticity_token: csrf.call(snooze_path, "patch") })
check.call(client.response.redirect? && bookmark.reload.snoozed?, "Snooze failed")
client.get("/bookmarks?filter=snoozed")
check.call(client.response.body.include?("bookmark_#{bookmark.id}"), "Snoozed view failed")
unsnooze_path = "/bookmarks/#{bookmark.id}/unsnooze"
client.patch(unsnooze_path, params: { authenticity_token: csrf.call(unsnooze_path, "patch") })
check.call(client.response.redirect? && bookmark.reload.snoozed_until.nil?, "Unsnooze failed")

client.get("/settings")
client.post("/api_tokens", params: { authenticity_token: csrf.call("/api_tokens"), api_token: { name: "Smoke reader", access: "read", lifetime: "30", current_password: password } })
check.call(client.response.status == 201, "API key generation failed")
raw_key = Nokogiri::HTML(client.response.body).at_css("#api-token")&.text
check.call(raw_key.present? && ApiToken.authenticate(raw_key).present?, "API key authentication failed")
client.get("/settings")
check.call(!client.response.body.include?(raw_key), "API key displayed more than once")
client.get("/api/v1/bookmarks?filter=read", headers: { "Authorization" => "Bearer #{raw_key}", "Accept" => "application/json" })
check.call(client.response.status == 200 && client.response.parsed_body["bookmarks"].any? { |row| row["id"] == bookmark.id }, "API failed")
client.delete("/api/v1/bookmarks/#{bookmark.id}", headers: { "Authorization" => "Bearer #{raw_key}", "Accept" => "application/json" })
check.call(client.response.status == 403 && Bookmark.exists?(bookmark.id), "Read-only API key permitted writes")

client.get("/collections/new")
client.post("/collections", params: { authenticity_token: csrf.call("/collections"), collection: { name: "Release shelf", description: "Release verification" } })
check.call(client.response.redirect? && user.collections.exists?(name: "Release shelf"), "Collection creation failed")
client.get("/library")
check.call(client.response.status == 200 && client.response.body.include?("Release shelf"), "Library page failed")

shelf = user.collections.find_by!(name: "Release shelf")
bookmark.update!(collection: shelf)
share_path = "/collections/#{shelf.id}/share"
client.post(share_path, params: { authenticity_token: csrf.call(share_path, "post") })
check.call(client.response.redirect? && shelf.reload.shared?, "Collection sharing failed")
shared_path = "/shared/collections/#{shelf.share_token}"
client.get(shared_path)
check.call(client.response.status == 200 && client.response.body.include?("Release verification"), "Shared collection page failed")
check.call(!client.response.body.include?("PRIVATE-RELEASE-NOTE"), "Shared collection leaked private notes")
client.get("/library")
client.delete(share_path, params: { authenticity_token: csrf.call(share_path, "delete") })
check.call(client.response.redirect? && !shelf.reload.shared?, "Stopping collection sharing failed")
client.get(shared_path)
check.call(client.response.status == 404, "Unshared collection link still works")

# Import preview is fetched with the page's CSRF meta token and writes nothing;
# the real JSON restore brings private notes back.
backup = ->(url) { Rack::Test::UploadedFile.new(StringIO.new([ { url: url, title: "Restore check", notes: "PRIVATE-RELEASE-NOTE", favorite: true } ].to_json), "application/json", original_filename: "backup.json") }
restore_url = "https://example.com/restore-#{SecureRandom.hex(6)}"
client.get("/import/new")
meta_token = Nokogiri::HTML(client.response.body).at_css("meta[name='csrf-token']")&.[]("content") || raise("Missing CSRF meta tag")
client.post("/import/preview", params: { file: backup.call(restore_url) }, headers: { "X-CSRF-Token" => meta_token })
check.call(client.response.status == 200 && client.response.body.include?("Ready to import 1 bookmark"), "Import preview failed")
check.call(!user.bookmarks.exists?(url: restore_url), "Import preview saved a bookmark")
client.get("/import/new")
client.post("/import", params: { file: backup.call(restore_url), authenticity_token: csrf.call("/import") })
restored = user.bookmarks.find_by(url: restore_url)
check.call(client.response.redirect? && restored&.favorite? && restored.notes == "PRIVATE-RELEASE-NOTE", "JSON restore failed")

# Two-step sign-in: a password alone must stop at the challenge afterwards.
client.get("/two_factor/new")
client.post("/two_factor", params: { authenticity_token: csrf.call("/two_factor"), current_password: password })
check.call(client.response.status == 201, "Two-step setup failed")
setup_secret = user.reload.otp_setup_secret(user.otp_pending_session_id)
client.post("/two_factor/verify", params: { authenticity_token: csrf.call("/two_factor/verify"), otp: ROTP::TOTP.new(setup_secret).now })
check.call(client.response.status == 201 && user.reload.otp_enabled?, "Two-step enable failed")
recovery_codes = Nokogiri::HTML(client.response.body).css("#recovery-codes code").map(&:text)
check.call(recovery_codes.size == 10, "Recovery codes missing")
client.get("/bookmarks")
client.delete("/session", params: { authenticity_token: csrf.call("/session") })
client.get("/session/new")
client.post("/session", params: { email_address: user.email_address, password: password, authenticity_token: csrf.call("/session") })
check.call(client.response.redirect? && client.response.location.include?("/login_challenge/new"), "Password alone completed a two-step sign-in")
client.get("/bookmarks")
check.call(client.response.redirect?, "Unverified sign-in reached the library")
client.get("/login_challenge/new")
client.post("/login_challenge", params: { authenticity_token: csrf.call("/login_challenge"), otp: recovery_codes.first })
check.call(client.response.redirect? && user.reload.otp_recovery_digests.size == 9, "Recovery code sign-in failed")
client.get("/bookmarks")
check.call(client.response.status == 200, "Verified sign-in failed")

bookmark.update!(favorite: true)
user.enable_public_sharing!
client.get("/shared/#{user.public_token}")
check.call(client.response.status == 200 && !client.response.body.include?("PRIVATE-RELEASE-NOTE"), "Sharing leaked notes or failed")
client.get("/shared/#{user.public_token}.rss")
check.call(client.response.status == 200 && !client.response.body.include?("PRIVATE-RELEASE-NOTE"), "RSS leaked notes or failed")
client.get("/sitemap.xml")
check.call(client.response.status == 200 && Nokogiri::XML(client.response.body).css("loc").size == 1, "Sitemap failed")
puts "Production-mode smoke passed: secure cookies, login, six pages, save, private notes, reading action, snooze, one-time API keys, read-only access, collections, secret collection links, import preview and JSON restore, two-step sign-in with recovery code, sharing, RSS and sitemap."
