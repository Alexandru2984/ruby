# Short, human labels for the session list. Only for display: the raw user
# agent is untrusted input and stays escaped in a tooltip.
module DeviceSessionsHelper
  BROWSERS = [
    [ /Edg(A|iOS)?\//, "Edge" ], [ /OPR\/|Opera/, "Opera" ], [ /SamsungBrowser/, "Samsung Internet" ],
    [ /Firefox\/|FxiOS/, "Firefox" ], [ /Chrome\/|CriOS/, "Chrome" ], [ /Version\/[\d.]+.*Safari\//, "Safari" ]
  ].freeze
  SYSTEMS = [
    [ /iPhone/, "iPhone" ], [ /iPad/, "iPad" ], [ /Android/, "Android" ], [ /Windows/, "Windows" ],
    [ /CrOS/, "ChromeOS" ], [ /Macintosh|Mac OS X/, "macOS" ], [ /Linux/, "Linux" ]
  ].freeze

  def device_label(user_agent)
    agent = user_agent.to_s
    return "Unknown device" if agent.blank?
    browser = BROWSERS.find { |pattern, _| agent.match?(pattern) }&.last
    system = SYSTEMS.find { |pattern, _| agent.match?(pattern) }&.last
    return "Unknown browser" unless browser || system
    [ browser || "Browser", system ].compact.join(" on ")
  end
end
