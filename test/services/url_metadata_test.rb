require "test_helper"

class UrlMetadataTest < ActiveSupport::TestCase
  BASE_URI = URI.parse("https://example.com/article")

  def with_resolved_addresses(addresses)
    Resolv.singleton_class.alias_method :__original_getaddresses, :getaddresses
    Resolv.define_singleton_method(:getaddresses) { |_host| addresses }
    yield
  ensure
    Resolv.singleton_class.alias_method :getaddresses, :__original_getaddresses
    Resolv.singleton_class.remove_method :__original_getaddresses
  end

  test "parse extracts og tags first" do
    html = <<~HTML
      <html><head>
        <title>Plain title</title>
        <meta property="og:title" content="OG title">
        <meta name="description" content="Plain description">
        <meta property="og:description" content="OG description">
      </head></html>
    HTML

    result = UrlMetadata.parse(html, BASE_URI)
    assert_equal "OG title", result.title
    assert_equal "OG description", result.description
  end

  test "parse falls back to title tag and meta description" do
    html = <<~HTML
      <html><head>
        <title>  Plain title  </title>
        <meta name="description" content="Plain description">
      </head></html>
    HTML

    result = UrlMetadata.parse(html, BASE_URI)
    assert_equal "Plain title", result.title
    assert_equal "Plain description", result.description
  end

  test "parse absolutizes the favicon link" do
    html = %(<html><head><link rel="icon" href="/assets/icon.png"></head></html>)

    result = UrlMetadata.parse(html, BASE_URI)
    assert_equal "https://example.com/assets/icon.png", result.favicon_url
  end

  test "parse defaults the favicon to /favicon.ico" do
    result = UrlMetadata.parse("<html></html>", BASE_URI)
    assert_equal "https://example.com/favicon.ico", result.favicon_url
  end

  test "blocked_host? refuses private, loopback and link-local addresses" do
    %w[
      0.0.0.1
      10.1.2.3
      100.64.0.1
      127.0.0.1
      169.254.1.1
      172.16.0.1
      192.168.1.1
      198.18.0.1
      224.0.0.1
      ::1
      ::ffff:127.0.0.1
      fc00::1
      fe80::1
      ff00::1
    ].each do |ip|
      assert UrlMetadata.blocked_host?(ip), "expected #{ip} to be blocked"
    end
  end

  test "blocked_host? refuses hosts that resolve to loopback" do
    assert UrlMetadata.blocked_host?("localhost")
  end

  test "blocked_host? refuses blank and unresolvable hosts" do
    assert UrlMetadata.blocked_host?("")
    assert UrlMetadata.blocked_host?(nil)
  end

  test "blocked_host? allows public addresses" do
    assert_not UrlMetadata.blocked_host?("1.1.1.1")
    assert_equal "2606:4700:4700::1111", UrlMetadata.resolve_public_address("2606:4700:4700::1111")
  end

  test "resolver rejects mixed public and private DNS answers" do
    with_resolved_addresses([ "93.184.216.34", "127.0.0.1" ]) do
      assert_nil UrlMetadata.resolve_public_address("attacker.example")
      assert UrlMetadata.blocked_host?("attacker.example")
    end
  end

  test "resolver returns the validated address used by the connection" do
    with_resolved_addresses([ "93.184.216.34" ]) do
      assert_equal "93.184.216.34", UrlMetadata.resolve_public_address("example.com")
    end
  end

  test "fetch refuses urls with blocked hosts without any http call" do
    assert_nil UrlMetadata.fetch("http://127.0.0.1/admin")
    assert_nil UrlMetadata.fetch("http://192.168.0.1:8080/router")
  end
end

class UrlMetadataTest
  test "special IPv6 transition networks and non-global addresses are blocked" do
    %w[64:ff9b:1::1 2001::1 2002:7f00:1:: 100::1 fec0::1 3fff::1].each do |address|
      # 3fff::/20 is documentation space and must not be contacted.
      assert UrlMetadata.blocked_host?(address), address
    end
  end

  test "background fetch refuses credentials and non-web ports" do
    assert_nil UrlMetadata.fetch("http://1.1.1.1:22/admin")
    assert_nil UrlMetadata.fetch("https://user:password@1.1.1.1/")
    assert_not LinkChecker.check("http://1.1.1.1:6379/").ok?
  end
end

class UrlMetadataTest
  test "redirects never follow a public URL into a private host credentials or non-web port" do
    targets = [ "http://127.0.0.1/admin", "http://[::1]/", "http://1.1.1.1:22/", "https://user:secret@1.1.1.1/" ]
    original = UrlMetadata.method(:perform_get)
    targets.each do |target|
      calls = 0
      UrlMetadata.define_singleton_method(:perform_get) do |_uri, _address|
        calls += 1
        Net::HTTPMovedPermanently.new("1.1", "301", "Moved").tap { |response| response["Location"] = target }
      end
      assert_nil UrlMetadata.fetch("https://1.1.1.1/article")
      assert_equal 1, calls, target
    end
  ensure
    UrlMetadata.define_singleton_method(:perform_get, original) if original
    UrlMetadata.singleton_class.send(:private, :perform_get)
  end
end
