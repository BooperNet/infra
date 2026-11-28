# Remote state in Cloudflare R2 through the S3-compatible API.
# The endpoint and credentials come from the environment (see README):
#   AWS_ENDPOINT_URL_S3, AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY
terraform {
  backend "s3" {
    bucket = "boopernet-tfstate"
    key    = "infra/terraform.tfstate"
    region = "auto"

    # Lock file next to the state (R2 supports the conditional writes this
    # needs). CI plans on PRs run with -lock=false and read-only keys.
    use_lockfile = true

    use_path_style              = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
  }
}
