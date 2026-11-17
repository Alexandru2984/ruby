# One filter implementation for the browser, API and rediscovery.
class BookmarkQuery
  FILTERS = { "" => "All", "unread" => "To read", "read" => "Read", "favorites" => "Favorites", "archived" => "Archived", "broken" => "Broken" }.freeze
  SORTS = { "newest" => "Newest", "oldest" => "Oldest", "title" => "Title", "most_visited" => "Most visited", "recently_visited" => "Recently visited" }.freeze

  def self.call(user, params)
    scope = user.bookmarks.includes(:tags, :collection)
    if params[:collection_id].present?
      collection = user.collections.find(params[:collection_id])
      scope = scope.where(collection: collection)
    end
    scope = case params[:filter]
    when "all"       then scope
    when "archived"  then scope.archived
    when "favorites" then scope.active.favorites
    when "broken"    then scope.active.broken
    when "unread"    then scope.active.unread
    when "read"      then scope.active.read
    else scope.active
    end
    scope = scope.tagged_with(params[:tag]) if params[:tag].present?
    scope = scope.search(params[:q].to_s.first(200)) if params[:q].present?
    scope.sorted_by(params[:sort])
  end
end
