# Read-only view of a collection behind its secret link. Shows titles, links,
# descriptions and tags only; never notes, owner details or archived links.
class SharedCollectionsController < ApplicationController
  allow_unauthenticated_access
  rate_limit to: 60, within: 1.minute, with: -> { head :too_many_requests }

  def show
    token = params.expect(:token).to_s
    @collection = Collection.find_by!(share_token: token) if token.length == 32
    raise ActiveRecord::RecordNotFound unless @collection
    scope = @collection.public_bookmarks

    respond_to do |format|
      format.html { @pagy, @bookmarks = pagy(scope) }
      format.rss  { @bookmarks = scope.limit(50) }
    end
  end
end
