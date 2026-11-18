class BookmarksController < ApplicationController
  RECHECK_COOLDOWN = 10.minutes

  before_action :set_bookmark, only: %i[ show edit update destroy visit toggle_favorite toggle_read archive unarchive recheck snooze unsnooze ]
  rate_limit to: 30, within: 1.minute, only: :create, by: -> { Current.user.id },
             with: -> { head :too_many_requests }
  rate_limit to: 20, within: 10.minutes, only: :recheck, name: "recheck", by: -> { Current.user.id },
             with: -> { redirect_to bookmarks_path(filter: "broken"), alert: "Too many link checks. Try again in a few minutes.", status: :see_other }

  # GET /bookmarks or /bookmarks.json
  def index
    @pagy, @bookmarks = pagy(BookmarkQuery.call(Current.user, params, hide_snoozed: true))
    @back_from_snooze = back_from_snooze
    @snoozed_count = Current.user.bookmarks.active.snoozed.count
    @collections = Current.user.collections.alphabetical
    @saved_searches = Current.user.saved_searches.order(:name)
    @counts = library_counts
    @top_tags = Current.user.tags.joins(:taggings).group(:id).order(Arel.sql("COUNT(taggings.id) DESC"), :name).limit(8)
  end

  def rediscover
    scope = BookmarkQuery.call(Current.user, params, hide_snoozed: true).active
    count = scope.count
    if count.positive?
      redirect_to bookmark_path(scope.offset(SecureRandom.random_number(count)).first)
    else
      redirect_to bookmarks_path, notice: "Save a few links first, then rediscover a bookmark."
    end
  end

  # GET /bookmarks/1 or /bookmarks/1.json
  def show
  end

  # GET /bookmarks/new — url/title can be prefilled, e.g. by the bookmarklet.
  # Prefilled by the bookmarklet (?url=&title=) and the installed app's share
  # target, where Android puts the shared link inside free-form ?text=.
  def new
    url = params[:url].presence || params[:text].to_s[%r{https?://[^\s<>"]+}]
    @bookmark = Current.user.bookmarks.new(url: url.to_s.first(2048), title: params[:title].to_s.first(255).presence)
    @existing = Current.user.bookmarks.find_by(url: @bookmark.url) if @bookmark.url.present?
  end

  # GET /bookmarks/1/edit
  def edit
  end

  # POST /bookmarks or /bookmarks.json
  def create
    @bookmark = Current.user.bookmarks.new(bookmark_params)

    if (existing = Current.user.bookmarks.find_by(url: @bookmark.url)) && request.format.html?
      return redirect_to existing, status: :see_other,
        notice: "Already in your library — saved #{helpers.time_ago_in_words(existing.created_at)} ago."
    end

    respond_to do |format|
      if @bookmark.save
        format.html do
          if params[:quick] == "1"
            redirect_to bookmarks_path, status: :see_other, notice: "Saved. The title and description are on their way."
          else
            redirect_to @bookmark, notice: "Bookmark was successfully created."
          end
        end
        format.json { render :show, status: :created, location: @bookmark }
      else
        format.html do
          if params[:quick] == "1"
            redirect_to bookmarks_path, status: :see_other, alert: @bookmark.errors.full_messages.to_sentence
          else
            render :new, status: :unprocessable_entity
          end
        end
        format.json { render json: @bookmark.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /bookmarks/1 or /bookmarks/1.json
  def update
    respond_to do |format|
      if @bookmark.update(bookmark_params)
        format.html { redirect_to @bookmark, notice: "Bookmark was successfully updated.", status: :see_other }
        format.json { render :show, status: :ok, location: @bookmark }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @bookmark.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /bookmarks/1 or /bookmarks/1.json
  def destroy
    @bookmark.destroy!

    respond_to do |format|
      format.html { redirect_to bookmarks_path, notice: "Bookmark deleted.", status: :see_other }
      format.json { head :no_content }
    end
  end

  # POST /bookmarks/bulk — applies one action to all selected bookmarks.
  def bulk
    if !params[:ids].nil? && (!params[:ids].is_a?(Array) || params[:ids].size > 100)
      return redirect_to bookmarks_path, alert: "Select at most 100 bookmarks at a time.", status: :see_other
    end
    selected = Current.user.bookmarks.where(id: Array(params[:ids]))

    if selected.none?
      return redirect_to bookmark_return_path, status: :see_other, alert: "No bookmarks selected."
    end

    subject = "#{selected.count} #{"bookmark".pluralize(selected.count)}"

    notice = case params[:bulk_action]
    when "archive"    then selected.update_all(archived_at: Time.current, snoozed_until: nil, updated_at: Time.current) && "Archived #{subject}."
    when "unarchive"  then selected.update_all(archived_at: nil, updated_at: Time.current) && "Restored #{subject}."
    when "favorite"   then selected.update_all(favorite: true, updated_at: Time.current) && "Favorited #{subject}."
    when "unfavorite" then selected.update_all(favorite: false, updated_at: Time.current) && "Unfavorited #{subject}."
    when "read"       then selected.update_all(read_at: Time.current, snoozed_until: nil, updated_at: Time.current) && "Marked #{subject} as read."
    when "unread"     then selected.update_all(read_at: nil, updated_at: Time.current) && "Moved #{subject} to your reading list."
    when "move"
      target = params[:target_collection_id].present? ? Current.user.collections.find(params[:target_collection_id]) : nil
      selected.update_all(collection_id: target&.id, updated_at: Time.current)
      "Moved #{subject}."
    when "delete"     then selected.destroy_all && "Deleted #{subject}."
    end

    if notice
      redirect_to bookmark_return_path, status: :see_other, notice: notice
    else
      redirect_to bookmark_return_path, status: :see_other, alert: "Unknown bulk action."
    end
  end

  # GET /bookmarks/export.{json,csv,html} — downloads all of the user's bookmarks.
  def export
    bookmarks = Current.user.bookmarks.includes(:tags, :collection).newest_first
    basename = "bookmarks-#{Date.current.iso8601}"

    respond_to do |format|
      format.json { send_data BookmarkExport.to_json(bookmarks), filename: "#{basename}.json", type: :json }
      format.csv  { send_data BookmarkExport.to_csv(bookmarks), filename: "#{basename}.csv", type: :csv }
      format.html { send_data BookmarkExport.to_netscape_html(bookmarks), filename: "#{basename}.html", type: :html }
    end
  end

  # GET /bookmarks/1/visit — counts the click-through, then sends the browser on.
  def visit
    @bookmark.register_visit!
    redirect_to @bookmark.url, allow_other_host: true
  end

  # PATCH /bookmarks/1/toggle_favorite
  def toggle_favorite
    @bookmark.update!(favorite: !@bookmark.favorite?)
    render_bookmark_change
  end

  def toggle_read
    # Reading a snoozed or returning link also settles its reminder.
    @bookmark.update!(@bookmark.read? ? { read_at: nil } : { read_at: Time.current, snoozed_until: nil })
    render_bookmark_change
  end

  # PATCH /bookmarks/1/archive
  def archive
    @bookmark.archive!
    flash[:undo] = { "action" => "unarchive", "id" => @bookmark.id }
    redirect_to bookmark_return_path, status: :see_other, notice: "Bookmark archived."
  end

  # PATCH /bookmarks/1/snooze?for=1d|3d|1w|1m
  def snooze
    choice = params[:for].to_s
    unless Bookmark::SNOOZE_CHOICES.key?(choice) && !@bookmark.archived?
      return redirect_to bookmark_return_path, status: :see_other, alert: "That bookmark cannot be snoozed like that."
    end
    @bookmark.snooze!(choice)
    flash[:undo] = { "action" => "unsnooze", "id" => @bookmark.id }
    redirect_to bookmark_return_path, status: :see_other,
      notice: "Snoozed. It comes back #{Bookmark::SNOOZE_CHOICES.fetch(choice).first.downcase} (#{helpers.l(@bookmark.snoozed_until.to_date, format: :long)})."
  end

  # PATCH /bookmarks/1/unsnooze[?read=1] — wakes a snoozed link now, or
  # settles one that came back (optionally marking it read).
  def unsnooze
    was_snoozed = @bookmark.snoozed?
    attributes = { snoozed_until: nil }
    attributes[:read_at] = @bookmark.read_at || Time.current if params[:read] == "1"
    @bookmark.update!(attributes)
    notice = if params[:undo] == "1" then "Undone. The bookmark is back."
    elsif params[:read] == "1" then "Marked read."
    elsif was_snoozed then "Back in your reading list."
    else "Reminder cleared."
    end
    redirect_to bookmark_return_path, status: :see_other, notice: notice
  end

  # PATCH /bookmarks/1/unarchive
  def unarchive
    @bookmark.unarchive!
    # An undo returns to the view the archive happened in.
    return redirect_to(bookmark_return_path, status: :see_other, notice: "Undone. The bookmark is back.") if params[:undo] == "1"
    redirect_to bookmark_return_path(fallback_filter: "archived"), status: :see_other, notice: "Bookmark restored."
  end

  # PATCH /bookmarks/1/recheck — queues an on-demand link check. The cooldown
  # starts immediately so repeated clicks cannot hammer the remote site.
  def recheck
    if @bookmark.link_checked_at&.after?(RECHECK_COOLDOWN.ago)
      redirect_back_or_to bookmark_path(@bookmark), status: :see_other,
        alert: "This link was checked #{helpers.time_ago_in_words(@bookmark.link_checked_at)} ago. Try again in a few minutes."
    else
      @bookmark.update_columns(link_checked_at: Time.current)
      CheckBookmarkLinkJob.perform_later(@bookmark)
      redirect_back_or_to bookmark_path(@bookmark), status: :see_other, notice: "Checking the link now. Refresh in a moment to see the result."
    end
  end

  private
    def bookmark_return_path(fallback_filter: nil)
      options = params.permit(:q, :tag, :filter, :sort, :collection_id, :page).to_h.compact_blank
      options["filter"] ||= fallback_filter if fallback_filter
      bookmarks_path(options)
    end

    # Links whose snooze ended, shown above the default view until read or
    # dismissed. Only on the plain first page so it never hides search results.
    def back_from_snooze
      return Bookmark.none if params.values_at(:q, :tag, :collection_id).any?(&:present?) || params[:filter].present? || params[:page].to_i > 1
      Current.user.bookmarks.active.back_from_snooze.order(snoozed_until: :desc, id: :desc).limit(5)
    end

    def library_counts
      active = Current.user.bookmarks.active
      { total: active.count, unread: active.unread.awake.count, favorites: active.favorites.count }
    end

    def render_bookmark_change
      respond_to do |format|
        format.turbo_stream do
          if params[:selectable] == "1"
            @pagy, @bookmarks = pagy(BookmarkQuery.call(Current.user, params, hide_snoozed: true))
            bookmark_stream = turbo_stream.replace("bookmarks-results", partial: "bookmarks/results", locals: { bookmarks: @bookmarks, pagy: @pagy })
          else
            bookmark_stream = turbo_stream.replace(@bookmark, partial: "bookmarks/bookmark", locals: { bookmark: @bookmark, selectable: false })
          end
          render turbo_stream: [ bookmark_stream, turbo_stream.replace("library-counts", partial: "bookmarks/counts", locals: { counts: library_counts }) ]
        end
        format.html { redirect_to bookmark_return_path, status: :see_other }
      end
    end

    # Use callbacks to share common setup or constraints between actions.
    def set_bookmark
      @bookmark = Current.user.bookmarks.find(params.expect(:id))
    end

    # Only allow a list of trusted parameters through.
    def bookmark_params
      params.expect(bookmark: [ :title, :url, :description, :tag_list, :notes, :collection_id ])
    end
end
