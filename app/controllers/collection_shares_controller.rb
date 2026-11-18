# Turns a collection's secret link on (or issues a new one) and off.
class CollectionSharesController < ApplicationController
  before_action :set_collection
  rate_limit to: 20, within: 10.minutes, by: -> { Current.user.id },
             with: -> { redirect_to library_path(anchor: "collections"), alert: "Too many sharing changes. Try again in a few minutes.", status: :see_other }

  def create
    renewing = @collection.shared?
    @collection.share!
    redirect_to library_path(anchor: helpers.dom_id(@collection)), status: :see_other,
      notice: renewing ? "New link created. The old link no longer works." : "Anyone with the link can now view “#{@collection.name}”."
  end

  def destroy
    @collection.unshare!
    redirect_to library_path(anchor: helpers.dom_id(@collection)), status: :see_other, notice: "“#{@collection.name}” is private again."
  end

  private
    def set_collection
      @collection = Current.user.collections.find(params.expect(:collection_id))
    end
end
