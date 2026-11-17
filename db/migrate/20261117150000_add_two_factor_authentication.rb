class AddTwoFactorAuthentication < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :otp_secret_ciphertext, :text
    add_column :users, :otp_enabled_at, :datetime
    add_column :users, :otp_last_used_at, :bigint
    add_column :users, :otp_recovery_digests, :json, null: false, default: []
    add_column :users, :otp_pending_ciphertext, :text
    add_column :users, :otp_pending_expires_at, :datetime
    add_column :users, :otp_pending_session_id, :bigint
    add_column :users, :otp_failed_attempts, :integer, null: false, default: 0
    add_column :users, :otp_failure_window_at, :datetime
    add_column :users, :otp_locked_until, :datetime
    add_column :users, :security_version, :integer, null: false, default: 0
    add_column :sessions, :mfa_verified_at, :datetime
    create_table :login_challenges do |t|
      t.references :user, null: false, foreign_key: true
      t.string :token_digest, null: false
      t.integer :security_version, null: false
      t.integer :attempts, null: false, default: 0
      t.datetime :expires_at, null: false
      t.datetime :consumed_at
      t.timestamps
    end
    add_index :login_challenges, :token_digest, unique: true
    add_index :login_challenges, :expires_at
  end
end
