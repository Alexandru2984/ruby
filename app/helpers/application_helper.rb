require "zlib"

module ApplicationHelper
  # Opens a small "save bookmark" window prefilled with the current page.
  def bookmarklet_javascript
    "javascript:void(window.open('#{new_bookmark_url}?url='+encodeURIComponent(location.href)+'&title='+encodeURIComponent(document.title),'_blank','width=640,height=720,noopener'))"
  end

  def bookmark_view_params
    params.permit(:q, :tag, :filter, :sort, :collection_id, :page).to_h
  end

  UNDO_ROUTES = { "unarchive" => :unarchive_bookmark_path, "unsnooze" => :unsnooze_bookmark_path }.freeze

  # flash[:undo] names an action and a record id, never a path, so only these
  # reversals can be offered. The controller still scopes the record.
  def undo_path(undo)
    return unless undo.respond_to?(:to_h)
    undo = undo.to_h.stringify_keys
    route = UNDO_ROUTES[undo["action"]]
    id = Integer(undo["id"].to_s, 10, exception: false)
    public_send(route, id) if route && id
  end

  MONOGRAM_PALETTES = [
    "bg-blue-100 text-blue-700 dark:bg-blue-950 dark:text-blue-300",
    "bg-emerald-100 text-emerald-700 dark:bg-emerald-950 dark:text-emerald-300",
    "bg-violet-100 text-violet-700 dark:bg-violet-950 dark:text-violet-300",
    "bg-amber-100 text-amber-800 dark:bg-amber-950 dark:text-amber-300",
    "bg-rose-100 text-rose-700 dark:bg-rose-950 dark:text-rose-300",
    "bg-cyan-100 text-cyan-800 dark:bg-cyan-950 dark:text-cyan-300"
  ].freeze

  # Stable per-site color, computed locally: no favicon requests to third parties.
  def monogram_classes(bookmark)
    MONOGRAM_PALETTES[Zlib.crc32(bookmark.host.to_s) % MONOGRAM_PALETTES.size]
  end

  def input_classes(errored: false)
    [
      "block w-full rounded-md border px-3 py-2 mt-2 shadow-sm bg-white dark:bg-zinc-900",
      errored ? "border-red-400 focus:outline-red-600" : "border-zinc-300 dark:border-zinc-700 focus:outline-blue-600"
    ].join(" ")
  end

  def button_classes(variant = :primary)
    base = "rounded-md px-3.5 py-2.5 font-medium cursor-pointer inline-block text-center max-w-full break-words"

    styles = case variant
    when :primary then "bg-blue-600 hover:bg-blue-500 text-white"
    when :danger  then "bg-red-600 hover:bg-red-500 text-white"
    else "bg-zinc-100 hover:bg-zinc-200 dark:bg-zinc-800 dark:hover:bg-zinc-700"
    end

    "#{base} #{styles}"
  end
end
