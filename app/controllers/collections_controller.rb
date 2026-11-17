class CollectionsController < ApplicationController
  before_action :set_collection, only: %i[ show edit update destroy ]

  def show
    redirect_to bookmarks_path(collection_id: @collection.id)
  end

  def new
    @collection = Current.user.collections.new
  end

  def create
    @collection = Current.user.collections.new(collection_params)
    if Current.user.with_lock { @collection.save }
      redirect_to library_path(anchor: "collections"), notice: "Collection created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @collection.update(collection_params)
      redirect_to library_path(anchor: "collections"), status: :see_other, notice: "Collection updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @collection.destroy!
    redirect_to library_path(anchor: "collections"), status: :see_other, notice: "Collection removed. Your bookmarks have been kept."
  end

  private
    def set_collection
      @collection = Current.user.collections.find(params.expect(:id))
    end

    def collection_params
      params.expect(collection: [ :name, :description ])
    end
end
