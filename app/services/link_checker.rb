require "net/http"

# Checks whether a bookmarked URL still responds. Reuses UrlMetadata's SSRF
# guard. A HEAD request is tried first; on any dead-looking answer the check
# is repeated with GET, since plenty of servers mishandle HEAD (405, 501 or
# even 5xx) while serving GET fine. 2xx/3xx counts as alive; auth walls
# (401/403) and rate limiting (429) are treated as alive too, since the link
# itself works.
class LinkChecker
  ALIVE_STATUSES = [ 401, 403, 429 ].freeze

  Result = Struct.new(:status, :code, keyword_init: true) do
    def ok? = status == "ok"
  end

  class << self
    def check(url)
      Timeout.timeout(UrlMetadata::REQUEST_TIMEOUT) { check_with_deadline(url) }
    rescue Timeout::Error
      broken
    end

    def check_with_deadline(url)
      uri = URI.parse(url)
      return broken unless UrlMetadata.web_uri?(uri)
      address = UrlMetadata.resolve_public_address(uri.host)
      return broken unless address

      head = begin
        classify(request(uri, Net::HTTP::Head, address))
      rescue *NETWORK_ERRORS
        nil
      end
      return head if head&.ok?

      classify(request(uri, Net::HTTP::Get, address))
    rescue URI::InvalidURIError, *NETWORK_ERRORS
      broken
    end

    private
      NETWORK_ERRORS = [ Timeout::Error, SystemCallError, SocketError,
                         OpenSSL::SSL::SSLError, EOFError, Net::ProtocolError ].freeze

      def classify(response)
        code = response.code.to_i
        alive = response.is_a?(Net::HTTPSuccess) || response.is_a?(Net::HTTPRedirection) || ALIVE_STATUSES.include?(code)

        Result.new(status: alive ? "ok" : "broken", code: code)
      end

      def request(uri, verb, address)
        BoundedHttp.request(uri, address: address, method: verb)
      end

      def broken
        Result.new(status: "broken", code: nil)
      end
  end
end
