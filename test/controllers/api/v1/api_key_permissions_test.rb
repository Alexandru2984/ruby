require "test_helper"

module Api
  module V1
    class ApiKeyPermissionsTest < ActionDispatch::IntegrationTest
      setup do
        @key, raw = ApiToken.issue!(user: users(:one), name: "Read only")
        @headers = { Authorization: "Bearer #{raw}" }
      end

      test "read keys can read their library but cannot create update or delete" do
        get api_v1_bookmarks_path, headers: @headers, as: :json
        assert_response :success
        assert @key.reload.last_used_at
        head api_v1_bookmark_path(bookmarks(:one)), headers: @headers
        assert_response :success
        assert_no_difference("Bookmark.count") do
          post api_v1_bookmarks_path, params: { bookmark: { url: "https://example.com/blocked" } }, headers: @headers, as: :json
          assert_response :forbidden
          delete api_v1_bookmark_path(bookmarks(:one)), headers: @headers, as: :json
          assert_response :forbidden
        end
        patch api_v1_bookmark_path(bookmarks(:one)), params: { bookmark: { title: "Changed" } }, headers: @headers, as: :json
        assert_response :forbidden
        assert_equal "Rails Guides", bookmarks(:one).reload.title
      end

      test "expired or revoked credentials return unauthorized" do
        @key.update!(expires_at: Time.current)
        get api_v1_bookmarks_path, headers: @headers, as: :json
        assert_response :unauthorized
        @key.destroy!
        get api_v1_bookmarks_path, headers: @headers, as: :json
        assert_response :unauthorized
      end

      test "query parameters and cookies are not API credentials" do
        raw = issue_api_key(users(:one))
        get api_v1_bookmarks_path(token: raw), as: :json
        assert_response :unauthorized
        sign_in_as users(:one)
        get api_v1_bookmarks_path, as: :json
        assert_response :unauthorized
      end
    end
  end
end
