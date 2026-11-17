# Run only in a release-check namespace with a cloned storage directory.
# Never set this marker in the live production storage directory.
abort "An isolated storage copy is required" unless ENV["BOOKMARKS_ISOLATED_SMOKE"] == "1" && Rails.root.join("storage/.release-check").file?

password = SecureRandom.base64(24)
user = User.create!(email_address: "release-check-#{SecureRandom.hex(8)}@example.test", password: password)
client = ActionDispatch::Integration::Session.new(Rails.application)
client.host!(ENV.fetch("APP_HOST", "ruby.micutu.com"))
client.https!

check = ->(condition, message) { raise message unless condition }
csrf = ->(action) do
  form = Nokogiri::HTML(client.response.body).css("form[action]").find { |node| URI.parse(node["action"]).path == action }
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

user.regenerate_api_token
client.get("/api/v1/bookmarks?filter=read", headers: { "Authorization" => "Bearer #{user.api_token}", "Accept" => "application/json" })
check.call(client.response.status == 200 && client.response.parsed_body["bookmarks"].any? { |row| row["id"] == bookmark.id }, "API failed")

bookmark.update!(favorite: true)
user.enable_public_sharing!
client.get("/shared/#{user.public_token}")
check.call(client.response.status == 200 && !client.response.body.include?("PRIVATE-RELEASE-NOTE"), "Sharing leaked notes or failed")
client.get("/shared/#{user.public_token}.rss")
check.call(client.response.status == 200 && !client.response.body.include?("PRIVATE-RELEASE-NOTE"), "RSS leaked notes or failed")
client.get("/sitemap.xml")
check.call(client.response.status == 200 && Nokogiri::XML(client.response.body).css("loc").size == 1, "Sitemap failed")
puts "Production-mode smoke passed: secure cookies, login, six pages, save, private notes, reading action, API, sharing, RSS and sitemap."
