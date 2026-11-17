# Checks one URL and records the result on every active bookmark that points
# to it, whichever account saved it.
class CheckLinkJob < ApplicationJob
  queue_as :default

  def perform(url)
    result = LinkChecker.check(url)
    Bookmark.active.where(url: url).update_all(link_status: result.status, link_checked_at: Time.current)
  end
end
