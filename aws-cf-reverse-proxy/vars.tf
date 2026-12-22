variable "aws_region" {
  type    = string
  default = "eu-west-2"
}

variable "luther_project" {
  type        = string
  description = "A short (three character) identifier for the project"
}

variable "luther_env" {
  type = string
}

variable "app_target_domain" {
  type = string
}

variable "duplicate_content_penalty_secret" {
  type = string
  # Static-site era SEO trick: CloudFront injects this string as the
  # `User-Agent` header on every origin request so the origin can detect
  # CF-routed traffic and serve `X-Robots-Tag: noindex` to avoid Google
  # duplicate-content penalties when both the CF domain and origin domain
  # were publicly indexable.
  #
  # Set to "" to skip the injection. Required for API/JSON origins where
  # the override destroys the real caller's User-Agent header and breaks
  # downstream observability (server logs show "luthersystems" for every
  # request regardless of who actually called).
  default = "luthersystems"
}

variable "origin_url" {
  type    = string
  default = ""
}

variable "use_302" {
  type    = bool
  default = false
}

variable "random_identifier" {
  type    = string
  default = ""
}

variable "cors_allowed_origins" {
  type        = list(string)
  description = "List of allowed origins for CORS"
  default     = []
}

variable "app_route53_zone_name" {
  type        = string
  description = "The exact Route53 zone name (e.g., app.luthersystems.com) to use for DNS validation and record creation"
  default     = ""
}

variable "app_naked_domain" {
  type        = string
  description = "Renamed to `app_route53_zone`"
  default     = ""
}

variable "origin_routes" {
  type        = map(string)
  description = "Optional map of path_pattern => origin_url. Overrides origin_url if set."
  default     = {}
}

variable "grpc_routes" {
  type        = map(string)
  default     = {}
  description = "Path-pattern => origin URL map for gRPC cache behaviors. Each entry registers an ordered_cache_behavior with grpc_config { enabled = true }. When non-empty, distribution http_version is automatically promoted to http2and3 (gRPC requires HTTP/2)."
}

variable "extra_forwarded_headers" {
  type        = list(string)
  default     = []
  description = "Additional request headers to whitelist in the cache policy — included in the cache key and forwarded to origin. Appended to the module defaults (Origin, Authorization, Accept, Content-Type, User-Agent). Use for custom headers like X-A2A-Task-Secret that downstream services depend on. At most 5: CloudFront allows 10 headers per cache policy by default. Put more in origin_request_headers."

  validation {
    # Past the quota CloudFront refuses the policy only at apply.
    condition     = length(var.extra_forwarded_headers) <= 5
    error_message = "extra_forwarded_headers takes at most 5 headers (the module's 5 make CloudFront's default cap of 10). Put the rest in origin_request_headers."
  }
}

variable "origin_request_headers" {
  type        = list(string)
  default     = []
  description = "Request headers to forward to the origin without putting them in the cache key, through an origin request policy. Use when the cache policy is full (10 headers by default). Requests that differ only in these headers share a cached response, so name only headers that do not change a cacheable response. Authorization cannot go here (CloudFront allows it only in the cache policy). At most 10, a fixed module limit (CloudFront's default quota). Needs cache_min_ttl and cache_default_ttl at 0."

  validation {
    condition = (
      length(var.origin_request_headers) <= 10 &&
      !contains([for h in var.origin_request_headers : lower(h)], "authorization") &&
      length(distinct([for h in var.origin_request_headers : lower(h)])) == length(var.origin_request_headers)
    )
    error_message = "origin_request_headers takes at most 10 headers, each once (names are case-insensitive), and not Authorization."
  }
}

variable "use_cors" {
  type    = bool
  default = false
}

variable "cache_min_ttl" {
  type    = number
  default = 0
}

variable "cache_max_ttl" {
  type    = number
  default = 300
}

# The TTL for a response that sends no Cache-Control or Expires. It is 0
# because the API and auth routes share the cache policy, and their
# responses set per-user cookies: a default TTL of 60 cached lutherauth's
# oauth_login with its Set-Cookie headers, so every login in the window
# shared one OAuth state (luthersystems/ui-infrastructure#487). A static
# origin that wants caching sends its own Cache-Control.
variable "cache_default_ttl" {
  type    = number
  default = 0
}

# The minimum time CloudFront caches a 4xx or 5xx that sends no
# Cache-Control (CloudFront's own default is 10 s). It is 0 because a cached
# error goes to every caller with the same cache key: one failed cookie-less
# login broke every new login in the window. An error that sends its own
# Cache-Control max-age is still cached for that time.
variable "error_caching_min_ttl" {
  type    = number
  default = 0
}

variable "origin_read_timeout" {
  description = "How long CloudFront should wait for a response from the origin (in seconds)"
  type        = number
  default     = 60
}

variable "web_acl_id" {
  type        = string
  default     = null
  description = "Optional WAFv2 Web ACL ARN to attach to the CloudFront distribution. Must be CLOUDFRONT-scope (created in us-east-1). Default null leaves the distribution un-WAFed (existing behaviour)."
}

variable "minimum_protocol_version" {
  type        = string
  default     = "TLSv1.2_2021"
  description = "CloudFront viewer TLS security policy. TLSv1.2_2021, the policy AWS recommends, allows only ECDHE key exchange with GCM or ChaCha20 suites: it drops the CBC suites and the RSA key exchange suites that TLSv1.2_2018 allows. A client that cannot do ECDHE (an old Java runtime, some TLS-inspecting proxies) then fails the handshake; set TLSv1.2_2018 to keep such clients working."
}

# An input, not a literal, because provider 5.x rejects nodejs26.x, and it
# checks a literal even where count is 0: a caller on provider 5.x could not
# take any newer release of these modules. Such a caller that creates this
# Lambda sets nodejs22.x until it moves to provider 6.58 or later. AWS
# supports Node.js 26 until April 2029, 22 until May 2027.
variable "lambda_runtime" {
  type        = string
  default     = "nodejs26.x"
  description = "Node.js runtime of the Lambda. The default needs AWS provider 6.58 or later; nodejs22.x works on 5.x."
}
