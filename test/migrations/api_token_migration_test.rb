require "test_helper"
require "tmpdir"
require_relative "../../db/migrate/20261117060000_create_api_tokens"

class ApiTokenMigrationRecord < ActiveRecord::Base
  self.abstract_class = true
end

class ApiTokenMigrationTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  test "legacy credentials retain their exact bearer value while plaintext is removed" do
    Dir.mktmpdir("bookmarks-token-migration") do |directory|
      ApiTokenMigrationRecord.establish_connection(adapter: "sqlite3", database: File.join(directory, "isolated.sqlite3"))
      connection = ApiTokenMigrationRecord.connection
      connection.create_table(:users) { |table| table.string :api_token }
      raw = SecureRandom.base58(24)
      connection.execute("INSERT INTO users (id, api_token) VALUES (1, #{connection.quote(raw)}), (2, NULL)")
      migration = CreateApiTokens.new
      migration.define_singleton_method(:connection) { connection }
      migration.suppress_messages { migration.up }
      rows = connection.select_all("SELECT * FROM api_tokens").to_a
      assert_equal 1, rows.size
      assert_equal 1, rows.first["user_id"]
      assert_equal Digest::SHA256.hexdigest(raw), rows.first["token_digest"]
      assert_equal "read_write", rows.first["access"]
      assert_nil rows.first["expires_at"]
      assert_equal raw.last(4), rows.first["last_four"]
      assert_empty connection.select_values("SELECT api_token FROM users WHERE api_token IS NOT NULL")
      assert_not_includes rows.first.values, raw
      assert_raises(ActiveRecord::IrreversibleMigration) { migration.down }
    ensure
      ApiTokenMigrationRecord.remove_connection
    end
  end
end
