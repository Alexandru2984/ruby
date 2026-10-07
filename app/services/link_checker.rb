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
      uri = URI.parse(url)
      return broken unless uri.is_a?(URI::HTTP)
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
        http = Net::HTTP.new(uri.host, uri.port)
        http.ipaddr = address
        http.use_ssl = uri.scheme == "https"
        http.open_timeout = UrlMetadata::OPEN_TIMEOUT
        http.read_timeout = UrlMetadata::READ_TIMEOUT

        http.start do
          request = verb.new(uri.request_uri)
          request["User-Agent"] = "BookmarksBot/1.0 (+link check)"
          http.request(request)
        end
      end

      def broken
        Result.new(status: "broken", code: nil)
      end
  end
end
