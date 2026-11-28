variable "account_id" {
  description = "Cloudflare account ID that owns the zone and Tunnel."
  type        = string
}

variable "domain" {
  description = "Domain managed by this Terraform configuration."
  type        = string
  default     = "boopernet.dev"
}

variable "tunnel_routes" {
  description = "Map of subdomain labels to local origin services, such as app = { service = \"http://localhost:3000\" }."
  type = map(object({
    service = string
  }))
  default = {}
}

variable "github_oauth_client_id" {
  description = "Client ID of the GitHub OAuth App used by Cloudflare Access."
  type        = string
}

variable "github_oauth_client_secret" {
  description = "Client secret of the GitHub OAuth App used by Cloudflare Access."
  type        = string
  sensitive   = true
}

variable "access_allowed_emails" {
  description = "GitHub account email addresses permitted to access hello.boopernet.dev."
  type        = set(string)
  # Kept out of git and redacted in plans; CI posts plans publicly.
  sensitive = true

  validation {
    condition     = length(var.access_allowed_emails) > 0
    error_message = "At least one Access allowlist email is required."
  }
}
