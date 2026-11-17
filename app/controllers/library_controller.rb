class LibraryController < ApplicationController
  def show
    @collections = Current.user.collections.left_joins(:bookmarks).select("collections.*, COUNT(bookmarks.id) AS bookmarks_count").group(:id).alphabetical
    @saved_searches = Current.user.saved_searches.includes(:collection).order(:name)
    @tags = Current.user.tags.left_joins(:taggings).select("tags.*, COUNT(taggings.id) AS bookmarks_count").group(:id).alphabetical
  end
end
