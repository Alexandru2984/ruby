class PagesController < ApplicationController
  allow_unauthenticated_access

  before_action :allow_indexing, only: %i[ home about ]

  def home
    render :about
  end

  def about
  end

  def sitemap
  end

  def robots
    render plain: "User-agent: *\nAllow: /$\nAllow: /about\nAllow: /sitemap.xml\nDisallow: /\n\nSitemap: #{sitemap_url(host: public_host, protocol: 'https')}\n"
  end

  private
    def allow_indexing
      response.headers["X-Robots-Tag"] = "index, follow"
    end

    def public_host
      ENV.fetch("APP_HOST", "ruby.micutu.com")
    end
    helper_method :public_host
end
