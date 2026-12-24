output "zone_id" {
  description = "Cloudflare zone ID for boopernet.dev."
  value       = cloudflare_zone.main.id
}

output "zone_nameservers" {
  description = "Nameservers to configure at the domain registrar when onboarding a new zone."
  value       = cloudflare_zone.main.name_servers
}

output "tunnel_id" {
  description = "ID of the Cloudflare Tunnel running on your local machine."
  value       = cloudflare_zero_trust_tunnel_cloudflared.local.id
}

output "control_access_aud" {
  description = "Access application AUD tag for control.boopernet.dev; the phone-remote service verifies JWTs against it."
  value       = cloudflare_zero_trust_access_application.control.aud
}

output "workbench_access_aud" {
  description = "Access application AUD tag for workbench.boopernet.dev; the workbench control plane verifies JWTs against it."
  value       = cloudflare_zero_trust_access_application.workbench.aud
}

output "flowstate_access_aud" {
  description = "Access application AUD tag for flowstate.boopernet.dev; the flowstate-tm service verifies JWTs against it (Podman secret flowstate_access_aud)."
  value       = cloudflare_zero_trust_access_application.flowstate.aud
}

output "preview_access_aud" {
  description = "Access application AUD tag for *.boopernet.dev; workbench preview sidecars verify JWTs against it (Podman secret wb_preview_access_aud)."
  value       = var.preview_service == null ? null : cloudflare_zero_trust_access_application.previews[0].aud
}

output "tabletop_access_aud" {
  description = "Access application AUD tag for lab-tabletop.boopernet.dev; the lab preview sidecar verifies JWTs against it (Podman secret wb_lab_shared_aud)."
  value       = var.preview_service == null ? null : cloudflare_zero_trust_access_application.tabletop[0].aud
}
