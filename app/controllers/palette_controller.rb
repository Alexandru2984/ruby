# Results for the Ctrl/Cmd+K command palette, rendered as an HTML fragment.
class PaletteController < ApplicationController
  RESULT_LIMIT = 8

  rate_limit to: 120, within: 1.minute, by: -> { Current.user.id }, with: -> { head :too_many_requests }

  def show
    @query = params[:q].to_s.strip.first(100)
    bookmarks = Current.user.bookmarks.active
    @bookmarks = if @query.present?
      bookmarks.search(@query).newest_first.limit(RESULT_LIMIT)
    else
      bookmarks.order(Arel.sql("COALESCE(bookmarks.last_visited_at, bookmarks.created_at) DESC"), id: :desc).limit(5)
    end
    @actions = actions.select { |label, _| @query.blank? || label.downcase.include?(@query.downcase) }
    render layout: false
  end

  private
    def actions
      [
        [ "New bookmark", new_bookmark_path ],
        [ "Reading list", bookmarks_path(filter: "unread") ],
        [ "Favorites", bookmarks_path(filter: "favorites") ],
        [ "Snoozed links", bookmarks_path(filter: "snoozed") ],
        [ "Rediscover a link", rediscover_bookmarks_path ],
        [ "Organize collections and tags", library_path ],
        [ "Stats", stats_path ],
        [ "Import bookmarks", new_import_path ],
        [ "Settings", settings_path ]
      ]
    end
end
