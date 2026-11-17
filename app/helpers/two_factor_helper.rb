require "base64"

module TwoFactorHelper
  def two_factor_qr(uri)
    svg = RQRCode::QRCode.new(uri).as_svg(module_size: 4, standalone: true, use_path: true)
    "data:image/svg+xml;base64,#{Base64.strict_encode64(svg)}"
  end
end
