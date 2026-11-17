class TagsController < ApplicationController
  before_action :set_tag
  def edit
  end

  def update
    @tag.rename_or_merge!(params.expect(tag: [ :name ]).fetch(:name))
    redirect_to library_path(anchor: "tags"), status: :see_other, notice: "Tag updated. Matching tags were merged and saved views updated."
  rescue ActiveRecord::RecordInvalid => error
    @tag = error.record
    render :edit, status: :unprocessable_entity
  end

  def destroy
    @tag.destroy!
    redirect_to library_path(anchor: "tags"), status: :see_other, notice: "Tag removed. Your bookmarks have been kept."
  end

  private
    def set_tag
      @tag = Current.user.tags.find(params.expect(:id))
    end
end
