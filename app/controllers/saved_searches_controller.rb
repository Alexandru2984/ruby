class SavedSearchesController < ApplicationController
  before_action :set_saved_search, only: %i[ show edit update destroy ]

  def show
    redirect_to bookmarks_path(@saved_search.query_params)
  end

  def new
    @saved_search = Current.user.saved_searches.new(filters: params.permit(*SavedSearch::FILTER_KEYS).to_h.compact_blank, collection_id: params[:collection_id])
    @saved_search.collection_id = nil unless Current.user.collections.exists?(id: @saved_search.collection_id)
  end

  def create
    @saved_search = Current.user.saved_searches.new(saved_search_params)
    if Current.user.with_lock { @saved_search.save }
      redirect_to library_path(anchor: "views"), notice: "View saved."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @saved_search.update(saved_search_params)
      redirect_to library_path(anchor: "views"), status: :see_other, notice: "View updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @saved_search.destroy!
    redirect_to library_path(anchor: "views"), status: :see_other, notice: "Saved view removed."
  end

  private
    def set_saved_search
      @saved_search = Current.user.saved_searches.find(params.expect(:id))
    end

    def saved_search_params
      params.expect(saved_search: [ :name, :collection_id, filters: SavedSearch::FILTER_KEYS ]).to_h.tap do |values|
        values["filters"] = values.fetch("filters", {}).compact_blank
      end
    end
end
