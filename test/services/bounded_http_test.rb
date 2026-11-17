require "test_helper"
require "socket"

class BoundedHttpTest < ActiveSupport::TestCase
  test "reads HTML through the pinned address without an environment proxy" do
    original = ENV["http_proxy"]
    ENV["http_proxy"] = "http://127.0.0.1:1"
    with_server("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: 17\r\n\r\n<title>OK</title>") do |uri|
      response = BoundedHttp.request(uri, address: "127.0.0.1", max_bytes: 32)
      assert_equal "<title>OK</title>", response.body
    end
  ensure
    ENV["http_proxy"] = original
  end

  test "rejects oversized declared bodies before reading any body" do
    with_server("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: 999999999\r\n\r\n") do |uri|
      assert_raises(BoundedHttp::BodyTooLarge) do
        BoundedHttp.request(uri, address: "127.0.0.1", max_bytes: 32)
      end
    end
  end

  test "bounds a chunked body even without content length or stream termination" do
    with_server("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nTransfer-Encoding: chunked\r\n\r\n40\r\n#{'x' * 64}\r\n") do |uri|
      assert_raises(BoundedHttp::BodyTooLarge) do
        BoundedHttp.request(uri, address: "127.0.0.1", max_bytes: 32)
      end
    end
  end

  test "link checks and redirects return headers without downloading bodies" do
    [ "200 OK", "302 Found" ].each do |status|
      with_server("HTTP/1.1 #{status}\r\nContent-Type: text/html\r\nContent-Length: 999999999\r\n\r\n") do |uri|
        assert_equal status.to_i, BoundedHttp.request(uri, address: "127.0.0.1").code.to_i
      end
    end
  end

  private
    def with_server(response)
      server = TCPServer.new("127.0.0.1", 0)
      worker = Thread.new do
        socket = server.accept
        while (line = socket.gets) && line != "\r\n"
          # Consume request headers.
        end
        socket.write(response)
        socket.read # Keep the unfinished response open until the client closes.
      rescue IOError, SystemCallError
        nil
      ensure
        socket&.close
      end
      Timeout.timeout(2) do
        yield URI.parse("http://example.com:#{server.addr[1]}/article")
      end
    ensure
      server&.close
      worker&.kill
      worker&.join
    end
end
