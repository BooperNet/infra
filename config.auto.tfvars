# Committed, non-secret configuration. The Access email list stays in the
# gitignored terraform.tfvars locally and in the ACCESS_ALLOWED_EMAILS
# secret in CI.

account_id = "1200bfd916f5098f44d83de7da73bc83"

tunnel_routes = {
  control = {
    service = "http://control:8080"
  }
  flowstate = {
    service = "http://flowstate:8080"
  }
  hello = {
    service = "http://hello:8000"
  }
  workbench = {
    service = "http://workbench-control:8080"
  }
}

# Every other subdomain (*.boopernet.dev): workbench previews, pv-<name>.
# Behind its own wildcard Access app; see main.tf.
preview_service = "http://preview-router:8080"
