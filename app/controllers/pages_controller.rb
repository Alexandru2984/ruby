class PagesController < ApplicationController
  allow_unauthenticated_access

  def about
    response.headers["X-Robots-Tag"] = "index, follow"
  end

  def sitemap
  end

  def robots
    render plain: "User-agent: *\nAllow: /about\nAllow: /sitemap.xml\nDisallow: /\n\nSitemap: #{sitemap_url(host: public_host, protocol: 'https')}\n"
  end

  private
    def public_host
      ENV.fetch("APP_HOST", "ruby.micutu.com")
    end
    helper_method :public_host
end
