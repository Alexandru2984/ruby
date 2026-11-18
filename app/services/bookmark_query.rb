# One filter implementation for the browser, API and rediscovery.
class BookmarkQuery
  FILTERS = { "" => "All", "unread" => "To read", "read" => "Read", "favorites" => "Favorites", "snoozed" => "Snoozed", "archived" => "Archived", "broken" => "Broken" }.freeze
  SORTS = { "newest" => "Newest", "oldest" => "Oldest", "title" => "Title", "most_visited" => "Most visited", "recently_visited" => "Recently visited" }.freeze

  # The browser hides snoozed links from the reading views unless searching;
  # the API keeps listing them (with snoozed_until) so syncing clients see all.
  def self.call(user, params, hide_snoozed: false)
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
    when "snoozed"   then scope.active.snoozed
    else scope.active
    end
    scope = scope.awake if hide_snoozed && params[:q].blank? && params[:filter].to_s.in?([ "", "unread" ])
    scope = scope.tagged_with(params[:tag]) if params[:tag].present?
    scope = scope.search(params[:q].to_s.first(200)) if params[:q].present?
    return scope.order(:snoozed_until, :id) if params[:filter] == "snoozed" && params[:sort].blank?
    scope.sorted_by(params[:sort])
  end
end
