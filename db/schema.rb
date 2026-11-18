# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_11_18_150000) do
  create_table "api_tokens", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "name", null: false
    t.string "token_digest", null: false
    t.string "last_four", null: false
    t.string "access", default: "read", null: false
    t.datetime "expires_at"
    t.datetime "last_used_at"
    t.datetime "rotated_at"
    t.boolean "legacy", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_api_tokens_on_token_digest", unique: true
    t.index ["user_id"], name: "index_api_tokens_on_user_id"
    t.check_constraint "access IN ('read', 'read_write')", name: "api_tokens_valid_access"
  end

  create_table "bookmarks", force: :cascade do |t|
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.text "description"
    t.string "favicon_url"
    t.boolean "favorite", default: false, null: false
    t.datetime "last_visited_at"
    t.datetime "link_checked_at"
    t.string "link_status"
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "url", null: false
    t.integer "user_id", null: false
    t.integer "visits_count", default: 0, null: false
    t.text "notes"
    t.datetime "read_at"
    t.integer "collection_id"
    t.datetime "snoozed_until"
    t.index ["collection_id"], name: "index_bookmarks_on_collection_id"
    t.index ["user_id", "archived_at", "read_at"], name: "index_bookmarks_on_user_id_and_archived_at_and_read_at"
    t.index ["user_id", "collection_id", "archived_at"], name: "index_bookmarks_on_user_id_and_collection_id_and_archived_at"
    t.index ["user_id", "created_at"], name: "index_bookmarks_on_user_id_and_created_at"
    t.index ["user_id", "snoozed_until"], name: "index_bookmarks_on_user_id_and_snoozed_until"
    t.index ["user_id", "url"], name: "index_bookmarks_on_user_id_and_url", unique: true
    t.index ["user_id"], name: "index_bookmarks_on_user_id"
  end

  create_table "collections", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "name", null: false, collation: "NOCASE"
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "share_token"
    t.datetime "shared_at"
    t.index ["id", "user_id"], name: "index_collections_on_id_and_user_id", unique: true
    t.index ["share_token"], name: "index_collections_on_share_token", unique: true
    t.index ["user_id", "name"], name: "index_collections_on_user_id_and_name", unique: true
    t.index ["user_id"], name: "index_collections_on_user_id"
  end

  create_table "login_challenges", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "token_digest", null: false
    t.integer "security_version", null: false
    t.integer "attempts", default: 0, null: false
    t.datetime "expires_at", null: false
    t.datetime "consumed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_login_challenges_on_expires_at"
    t.index ["token_digest"], name: "index_login_challenges_on_token_digest", unique: true
    t.index ["user_id"], name: "index_login_challenges_on_user_id"
  end

  create_table "saved_searches", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "collection_id"
    t.string "name", null: false, collation: "NOCASE"
    t.json "filters", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["collection_id"], name: "index_saved_searches_on_collection_id"
    t.index ["user_id", "name"], name: "index_saved_searches_on_user_id_and_name", unique: true
    t.index ["user_id"], name: "index_saved_searches_on_user_id"
  end

  create_table "sessions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "ip_address"
    t.datetime "updated_at", null: false
    t.string "user_agent"
    t.integer "user_id", null: false
    t.datetime "mfa_verified_at"
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "taggings", force: :cascade do |t|
    t.integer "bookmark_id", null: false
    t.datetime "created_at", null: false
    t.integer "tag_id", null: false
    t.datetime "updated_at", null: false
    t.index ["bookmark_id", "tag_id"], name: "index_taggings_on_bookmark_id_and_tag_id", unique: true
    t.index ["bookmark_id"], name: "index_taggings_on_bookmark_id"
    t.index ["tag_id"], name: "index_taggings_on_tag_id"
  end

  create_table "tags", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["user_id", "name"], name: "index_tags_on_user_id_and_name", unique: true
    t.index ["user_id"], name: "index_tags_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "api_token"
    t.datetime "created_at", null: false
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.string "public_token"
    t.datetime "updated_at", null: false
    t.text "otp_secret_ciphertext"
    t.datetime "otp_enabled_at"
    t.bigint "otp_last_used_at"
    t.json "otp_recovery_digests", default: [], null: false
    t.text "otp_pending_ciphertext"
    t.datetime "otp_pending_expires_at"
    t.bigint "otp_pending_session_id"
    t.integer "otp_failed_attempts", default: 0, null: false
    t.datetime "otp_failure_window_at"
    t.datetime "otp_locked_until"
    t.integer "security_version", default: 0, null: false
    t.index ["api_token"], name: "index_users_on_api_token", unique: true
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
    t.index ["public_token"], name: "index_users_on_public_token", unique: true
  end

  add_foreign_key "api_tokens", "users"
  add_foreign_key "bookmarks", "collections", column: ["collection_id", "user_id"], primary_key: ["id", "user_id"]
  add_foreign_key "bookmarks", "users"
  add_foreign_key "collections", "users"
  add_foreign_key "login_challenges", "users"
  add_foreign_key "saved_searches", "collections", column: ["collection_id", "user_id"], primary_key: ["id", "user_id"]
  add_foreign_key "saved_searches", "users"
  add_foreign_key "sessions", "users"
  add_foreign_key "taggings", "bookmarks"
  add_foreign_key "taggings", "tags"
  add_foreign_key "tags", "users"
end
