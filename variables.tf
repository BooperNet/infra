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

variable "preview_service" {
  description = "Origin for every subdomain without a route (*.domain): the workbench preview router. Null: no wildcard record, route or Access app."
  type        = string
  default     = null
}

variable "access_team_name" {
  description = "Cloudflare Access team name (<name>.cloudflareaccess.com), for cloudflared's own token check."
  type        = string
  default     = "boopernet-auth"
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

variable "access_friend_emails" {
  description = "Email addresses of friends permitted to access lab-tabletop.boopernet.dev, and nothing else."
  type        = set(string)
  default     = []
  # Kept out of git and redacted in plans; CI posts plans publicly.
  sensitive = true
}
