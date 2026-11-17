# Fans out one check per distinct active URL. Scheduled daily via
# config/recurring.yml; archived bookmarks are left alone.
#
# Many accounts can save the same URL, or many URLs on one host. Checking each
# URL once and spacing requests to the same host keeps this server from being
# used to flood a third-party site.
class CheckAllBookmarkLinksJob < ApplicationJob
  queue_as :default

  PER_HOST_SPACING = 10.seconds
  BATCH_SIZE = 1_000

  def perform
    slots = Hash.new(0)
    each_distinct_url do |url|
      host = host_for(url)
      wait = slots[host] * PER_HOST_SPACING
      slots[host] += 1
      CheckLinkJob.set(wait: wait).perform_later(url)
    end
  end

  private
    # Keyset pagination keeps memory bounded however large the library grows.
    def each_distinct_url
      last = nil
      loop do
        scope = Bookmark.active.distinct.order(:url).limit(BATCH_SIZE)
        scope = scope.where("url > ?", last) if last
        urls = scope.pluck(:url)
        break if urls.empty?
        urls.each { |url| yield url }
        last = urls.last
      end
    end

    def host_for(url)
      URI.parse(url).host.to_s.downcase
    rescue URI::InvalidURIError
      ""
    end
end
