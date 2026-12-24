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
      # The tabletop game, shared with friends: its own Access app, so
      # cloudflared checks that app's token. Before the wildcard, which would
      # otherwise catch it.
      var.preview_service == null ? [] : [{
        hostname = "lab-tabletop.${var.domain}"
        service  = var.preview_service
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.tabletop[0].aud]
          }
        }
      }],
      # Every other subdomain: workbench previews (pv-<name>). After the named
      # routes, so they keep their own services. cloudflared also checks the
      # previews app's Access token before it forwards anything.
      var.preview_service == null ? [] : [{
        hostname = "*.${var.domain}"
        service  = var.preview_service
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.previews[0].aud]
          }
        }
      }],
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

# Wildcard for previews. Named routes keep their own records, which win.
resource "cloudflare_dns_record" "preview" {
  count = var.preview_service == null ? 0 : 1

  zone_id = cloudflare_zone.main.id
  name    = "*.${var.domain}"
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.local.id}.cfargotunnel.com"
  ttl     = 1
  proxied = true

  # Never resolvable before Access covers it.
  depends_on = [cloudflare_zero_trust_access_application.previews]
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

# Emails a code to the address, so people without a GitHub account can sign
# in. Only applications that list it in allowed_idps offer it.
resource "cloudflare_zero_trust_access_identity_provider" "otp" {
  account_id = var.account_id
  name       = "One-time PIN"
  type       = "onetimepin"
  config     = {}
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

# FlowState TM: threat modeling editor. It stores threat models and users'
# encrypted GitHub tokens, so it gets its own Access application. The service
# verifies this AUD on every request.
resource "cloudflare_zero_trust_access_application" "flowstate" {
  account_id = var.account_id
  name       = "FlowState TM"
  domain     = "flowstate.${var.domain}"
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

# Workbench previews: a workbench's web server at pv-<name>.boopernet.dev,
# written by an agent. This app covers every subdomain without a more specific
# app, so a new route is behind Access even before it gets its own; a public
# site needs its own app with a bypass policy. The workbench's preview sidecar
# verifies this AUD on every request, and so does cloudflared.
resource "cloudflare_zero_trust_access_application" "previews" {
  count = var.preview_service == null ? 0 : 1

  account_id = var.account_id
  name       = "Workbench previews (and other subdomains)"
  domain     = "*.${var.domain}"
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

# The tabletop game (a lab service, lab-tabletop.boopernet.dev): the one
# application friends are allowed into. Never add access_friend_emails to
# another application's policy. The lab's preview sidecar verifies this AUD.
resource "cloudflare_zero_trust_access_application" "tabletop" {
  count = var.preview_service == null ? 0 : 1

  account_id = var.account_id
  name       = "Tabletop"
  domain     = "lab-tabletop.${var.domain}"
  type       = "self_hosted"

  allowed_idps = [
    cloudflare_zero_trust_access_identity_provider.github.id,
    cloudflare_zero_trust_access_identity_provider.otp.id,
  ]
  # A login page with both choices; skipping it works with one method only.
  auto_redirect_to_identity  = false
  session_duration           = "24h"
  http_only_cookie_attribute = true
  same_site_cookie_attribute = "lax"

  policies = [{
    name       = "Allow owner and friends"
    decision   = "allow"
    precedence = 1
    include = [
      for email in setunion(var.access_allowed_emails, var.access_friend_emails) : {
        email = {
          email = email
        }
      }
    ]
  }]
}
