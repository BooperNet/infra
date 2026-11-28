resource "cloudflare_zone" "main" {
  account = {
    id = var.account_id
  }
  name = var.domain
  type = "full"
}

resource "cloudflare_zero_trust_tunnel_cloudflared" "local" {
  account_id = var.account_id
  name       = "boopernet-local"
  config_src = "cloudflare"
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "local" {
  account_id = var.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.local.id
  source     = "cloudflare"

  config = {
    ingress = concat(
      [
        for label, route in var.tunnel_routes : {
          hostname = "${label}.${var.domain}"
          service  = route.service
        }
      ],
      [{ service = "http_status:404" }]
    )
  }
}

resource "cloudflare_dns_record" "tunnel" {
  for_each = var.tunnel_routes

  zone_id = cloudflare_zone.main.id
  name    = "${each.key}.${var.domain}"
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.local.id}.cfargotunnel.com"
  ttl     = 1
  proxied = true
}

resource "cloudflare_zero_trust_access_identity_provider" "github" {
  account_id = var.account_id
  name       = "GitHub"
  type       = "github"

  config = {
    client_id     = var.github_oauth_client_id
    client_secret = var.github_oauth_client_secret
  }
}

resource "cloudflare_zero_trust_access_application" "hello" {
  account_id = var.account_id
  name       = "Hello"
  domain     = "hello.${var.domain}"
  type       = "self_hosted"

  allowed_idps = [
    cloudflare_zero_trust_access_identity_provider.github.id,
  ]
  auto_redirect_to_identity = true
  session_duration          = "24h"

  policies = [{
    name       = "Allow GitHub email addresses"
    decision   = "allow"
    precedence = 1
    include = [
      for email in var.access_allowed_emails : {
        email = {
          email = email
        }
      }
    ]
  }]
}

# phone-remote: iPhone touchpad/keyboard for the Mac. Input control, so it
# gets its own Access application and a shorter session than hello. The
# service also verifies this application's AUD tag on every request.
resource "cloudflare_zero_trust_access_application" "control" {
  account_id = var.account_id
  name       = "Booper Remote control"
  domain     = "control.${var.domain}"
  type       = "self_hosted"

  allowed_idps = [
    cloudflare_zero_trust_access_identity_provider.github.id,
  ]
  auto_redirect_to_identity  = true
  session_duration           = "12h"
  http_only_cookie_attribute = true
  same_site_cookie_attribute = "lax"

  policies = [{
    name       = "Allow GitHub email addresses"
    decision   = "allow"
    precedence = 1
    include = [
      for email in var.access_allowed_emails : {
        email = {
          email = email
        }
      }
    ]
  }]
}

# Workbench control plane: creates and destroys agent workbenches and approves
# PRs as the user. It holds the Podman socket, so it gets its own Access
# application and a short session. The service verifies this AUD on every
# request.
resource "cloudflare_zero_trust_access_application" "workbench" {
  account_id = var.account_id
  name       = "Workbench control plane"
  domain     = "workbench.${var.domain}"
  type       = "self_hosted"

  allowed_idps = [
    cloudflare_zero_trust_access_identity_provider.github.id,
  ]
  auto_redirect_to_identity  = true
  session_duration           = "12h"
  http_only_cookie_attribute = true
  same_site_cookie_attribute = "lax"

  policies = [{
    name       = "Allow GitHub email addresses"
    decision   = "allow"
    precedence = 1
    include = [
      for email in var.access_allowed_emails : {
        email = {
          email = email
        }
      }
    ]
  }]
}
