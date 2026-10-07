require "ipaddr"
require "net/http"
require "resolv"

# Fetches page metadata (title, description, favicon) for a bookmarked URL.
#
# Defensive by design, since it fetches arbitrary user-supplied URLs from the
# server: private/loopback/link-local hosts are refused (SSRF), redirects are
# re-checked hop by hop, and responses are size- and time-capped.
class UrlMetadata
  Result = Struct.new(:title, :description, :favicon_url, keyword_init: true)

  # Raised for transient network conditions so the job can retry.
  class FetchError < StandardError; end

  MAX_REDIRECTS = 3
  MAX_BODY_BYTES = 512 * 1024
  OPEN_TIMEOUT = 5
  READ_TIMEOUT = 5
  BLOCKED_NETWORKS = %w[
    0.0.0.0/8
    10.0.0.0/8
    100.64.0.0/10
    127.0.0.0/8
    169.254.0.0/16
    172.16.0.0/12
    192.0.0.0/24
    192.0.2.0/24
    192.168.0.0/16
    198.18.0.0/15
    198.51.100.0/24
    203.0.113.0/24
    224.0.0.0/4
    240.0.0.0/4
    ::/128
    ::1/128
    ::ffff:0:0/96
    64:ff9b::/96
    100::/64
    2001:db8::/32
    fc00::/7
    fe80::/10
    ff00::/8
  ].map { |network| IPAddr.new(network) }.freeze

  class << self
    # Returns a Result, or nil when the URL can't or shouldn't be summarized
    # (blocked host, non-HTML content, HTTP error status).
    def fetch(url)
      response, final_uri = get_following_redirects(url)
      return nil unless response.is_a?(Net::HTTPSuccess)
      return nil unless response["Content-Type"].to_s.match?(%r{\btext/html\b}i)

      parse(read_capped_body(response), final_uri)
    end

    def parse(html, base_uri)
      doc = Nokogiri::HTML(html)

      Result.new(
        title: text_of(doc.at_css("meta[property='og:title']")&.[]("content")) || text_of(doc.at_css("title")&.text),
        description: text_of(doc.at_css("meta[property='og:description']")&.[]("content")) ||
                     text_of(doc.at_css("meta[name='description']")&.[]("content")),
        favicon_url: favicon_from(doc, base_uri)
      )
    end

    def resolve_public_address(host)
      return if host.blank?

      normalized_host = host.delete_prefix("[").delete_suffix("]")
      addresses = ip_literal?(normalized_host) ? [ IPAddr.new(normalized_host) ] :
        Resolv.getaddresses(normalized_host).map { |ip| IPAddr.new(ip) }

      return if addresses.empty? || addresses.any? { |address| blocked_address?(address) }

      addresses.first.to_s
    rescue IPAddr::InvalidAddressError, Resolv::ResolvError
      nil
    end

    def blocked_host?(host) = resolve_public_address(host).nil?

    private
      def get_following_redirects(url)
        uri = URI.parse(url)

        (MAX_REDIRECTS + 1).times do
          return nil unless uri.is_a?(URI::HTTP)
          address = resolve_public_address(uri.host)
          return nil unless address

          response = perform_get(uri, address)

          if response.is_a?(Net::HTTPRedirection)
            location = response["Location"]
            return nil if location.blank?

            uri = URI.join(uri, location)
            next
          end

          return [ response, uri ]
        end

        nil
      rescue URI::InvalidURIError, ArgumentError
        nil
      end

      def perform_get(uri, address)
        http = Net::HTTP.new(uri.host, uri.port)
        http.ipaddr = address
        http.use_ssl = uri.scheme == "https"
        http.open_timeout = OPEN_TIMEOUT
        http.read_timeout = READ_TIMEOUT

        http.start do
          request = Net::HTTP::Get.new(uri.request_uri)
          request["User-Agent"] = "BookmarksBot/1.0 (+metadata fetch)"
          request["Accept"] = "text/html"
          http.request(request)
        end
      rescue Timeout::Error, SystemCallError, SocketError, OpenSSL::SSL::SSLError, EOFError, Net::ProtocolError => e
        raise FetchError, "#{uri.host}: #{e.class}"
      end

      def read_capped_body(response)
        body = response.body.to_s
        body.byteslice(0, MAX_BODY_BYTES) || ""
      end

      def favicon_from(doc, base_uri)
        link = doc.css("link[rel]").find do |node|
          rel_tokens = node["rel"].to_s.downcase.split(/\s+/)
          rel_tokens.include?("icon") || rel_tokens.include?("apple-touch-icon")
        end

        href = link&.[]("href")
        icon_uri = href.present? ? URI.join(base_uri, href) : URI.join(base_uri, "/favicon.ico")

        return nil unless icon_uri.is_a?(URI::HTTP)
        return nil if icon_uri.to_s.length > 2048

        icon_uri.to_s
      rescue URI::InvalidURIError, ArgumentError
        nil
      end

      def blocked_address?(address)
        BLOCKED_NETWORKS.any? { |network| network.include?(address) }
      end

      def text_of(value)
        text = value.to_s.strip
        text.presence
      end

      def ip_literal?(host)
        IPAddr.new(host)
        true
      rescue IPAddr::InvalidAddressError
        false
      end
  end
end
