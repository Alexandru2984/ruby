# The trusted ingress supplies X-Forwarded-*; client-supplied RFC 7239
# Forwarded headers must not control IP-based limits, scheme or host.
Rack::Request.forwarded_priority = [ :x_forwarded ]
