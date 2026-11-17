require "digest"

class CreateApiTokens < ActiveRecord::Migration[8.1]
  def up
    create_table :api_tokens do |t|
      t.references :user, null: false, foreign_key: true
      t.string :name, null: false
      t.string :token_digest, null: false
      t.string :last_four, null: false
      t.string :access, null: false, default: "read"
      t.datetime :expires_at
      t.datetime :last_used_at
      t.datetime :rotated_at
      t.boolean :legacy, null: false, default: false
      t.timestamps
    end
    add_index :api_tokens, :token_digest, unique: true
    add_check_constraint :api_tokens, "access IN ('read', 'read_write')", name: "api_tokens_valid_access"

    now = connection.quote(Time.current)
    last_id = 0
    loop do
      rows = connection.select_rows("SELECT id, api_token FROM users WHERE id > #{last_id.to_i} AND api_token IS NOT NULL AND api_token != '' ORDER BY id LIMIT 1000")
      break if rows.empty?

      rows.each do |id, raw|
        digest = connection.quote(Digest::SHA256.hexdigest(raw))
        hint = connection.quote(raw.last(4))
        connection.execute("INSERT INTO api_tokens (user_id, name, token_digest, last_four, access, legacy, created_at, updated_at) VALUES (#{id.to_i}, 'Existing API key', #{digest}, #{hint}, 'read_write', 1, #{now}, #{now})")
      end
      last_id = rows.last.first
    end

    # Old clients keep their bearer credential; current rows retain only its hash.
    execute "PRAGMA secure_delete = ON"
    execute "UPDATE users SET api_token = NULL WHERE api_token IS NOT NULL"
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Plaintext API credentials cannot be reconstructed from digests."
  end
end
