class ImportsController < ApplicationController
  MAX_FILE_SIZE = 5.megabytes

  rate_limit to: 5, within: 1.minute, only: :create, with: -> { redirect_to new_import_path, alert: "Try again later." }
  rate_limit to: 20, within: 1.minute, only: :preview, name: "import-preview", with: -> { render_preview_error("Too many previews. Try again in a minute.", :too_many_requests) }

  def new
  end

  # Fetched by the import form when a file is chosen: a dry run that writes
  # nothing and renders a summary fragment above the Import button.
  def preview
    data = uploaded_data or return render_preview_error(@file_error, :unprocessable_entity)
    @result = BookmarkImport.call(user: Current.user, data: data, dry_run: true)
    render partial: "imports/preview", locals: { result: @result }
  rescue BookmarkImport::InvalidFile => error
    render_preview_error(error.message, :unprocessable_entity)
  end

  def create
    data = uploaded_data or return redirect_to(new_import_path, alert: @file_error)
    result = BookmarkImport.call(user: Current.user, data: data)
    redirect_to bookmarks_path, notice: summary(result)
  rescue BookmarkImport::InvalidFile => error
    redirect_to new_import_path, alert: error.message
  end

  private
    def uploaded_data
      file = params[:file]
      if !file.respond_to?(:read)
        @file_error = "Choose a bookmarks file to import."
        nil
      elsif file.size > MAX_FILE_SIZE
        @file_error = "File is too large (5 MB max)."
        nil
      else
        file.read
      end
    end

    def summary(result)
      message = "Imported #{result.imported} #{"bookmark".pluralize(result.imported)}, skipped #{result.skipped}."
      message += " #{result.deferred} more are waiting: import the same file again to continue." if result.deferred.positive?
      message += " Only the first #{BookmarkImport::MAX_ENTRIES} links in a file are read." if result.ignored.positive?
      message
    end

    def render_preview_error(message, status)
      render partial: "imports/preview_error", locals: { message: message }, status: status
    end
end
