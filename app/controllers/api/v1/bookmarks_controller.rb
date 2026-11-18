module Api
  module V1
    class BookmarksController < BaseController
      # GET /api/v1/bookmarks?q=&tag=&filter=&sort=&page=
      def index
        pagy, bookmarks = pagy(BookmarkQuery.call(current_user, params))

        render json: {
          bookmarks: bookmarks.map { |bookmark| bookmark_json(bookmark) },
          page: pagy.page,
          pages: pagy.pages,
          count: pagy.count
        }
      end

      # GET /api/v1/bookmarks/1
      def show
        render json: bookmark_json(bookmark)
      end

      # POST /api/v1/bookmarks
      def create
        new_bookmark = current_user.bookmarks.new(bookmark_params)

        if new_bookmark.save
          render json: bookmark_json(new_bookmark), status: :created
        else
          existing = current_user.bookmarks.find_by(url: new_bookmark.url)
          render json: { errors: new_bookmark.errors.full_messages, existing_id: existing&.id }.compact, status: :unprocessable_entity
        end
      end

      def update
        if bookmark.update(bookmark_params)
          render json: bookmark_json(bookmark)
        else
          render json: { errors: bookmark.errors.full_messages }, status: :unprocessable_entity
        end
      end

      # DELETE /api/v1/bookmarks/1
      def destroy
        bookmark.destroy!
        head :no_content
      end

      private
        def bookmark
          @bookmark ||= current_user.bookmarks.find(params.expect(:id))
        end

        def bookmark_params
          attributes = params.expect(bookmark: [ :url, :title, :description, :tag_list, :favorite, :notes, :read, :collection_id ])
          if attributes.key?(:read)
            attributes[:read_at] = ActiveModel::Type::Boolean.new.cast(attributes.delete(:read)) ? Time.current : nil
          end
          attributes
        end

        def bookmark_json(bookmark)
          {
            id: bookmark.id,
            title: bookmark.title,
            url: bookmark.url,
            description: bookmark.description,
            notes: bookmark.notes,
            collection: bookmark.collection && { id: bookmark.collection.id, name: bookmark.collection.name },
            read: bookmark.read?,
            read_at: bookmark.read_at&.iso8601,
            link_status: bookmark.link_status,
            tags: bookmark.tags.map(&:name).sort,
            favorite: bookmark.favorite?,
            archived: bookmark.archived?,
            snoozed_until: bookmark.snoozed_until&.iso8601,
            visits: bookmark.visits_count,
            created_at: bookmark.created_at.iso8601,
            updated_at: bookmark.updated_at.iso8601
          }
        end
    end
  end
end
