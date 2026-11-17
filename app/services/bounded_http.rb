require "net/http"
require "timeout"

# Callers validate the URL and pin a public IP before using this transport.
class BoundedHttp
  class BodyTooLarge < StandardError; end

  def self.request(uri, address:, method: Net::HTTP::Get, max_bytes: 0)
    # Explicit nil proxy: environment proxies must not bypass IP pinning.
    http = Net::HTTP.new(uri.hostname, uri.port, nil)
    http.ipaddr = address
    http.use_ssl = uri.scheme == "https"
    http.open_timeout = 5
    http.read_timeout = 5
    http.write_timeout = 5
    http.max_retries = 0

    request = method.new(uri.request_uri)
    request["User-Agent"] = "BookmarksBot/1.0"
    request["Accept"] = "text/html"
    request["Accept-Encoding"] = "identity"

    http.start do
      # Exiting early closes the connection without draining unneeded bodies.
      catch(:headers_only) do
        http.request(request) do |response|
          unless max_bytes.positive? && response.is_a?(Net::HTTPSuccess) &&
                 response["Content-Type"].to_s.match?(%r{\btext/html\b}i)
            throw :headers_only, response
          end
          raise BodyTooLarge if response["Content-Length"].to_i > max_bytes

          body = +""
          response.read_body do |chunk|
            raise BodyTooLarge if body.bytesize + chunk.bytesize > max_bytes
            body << chunk
          end
          response.body = body
        end
      end
    end
  end
end
