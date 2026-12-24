# Cloudflare infrastructure

Terraform manages the `boopernet.dev` zone, the `boopernet-local` Cloudflare
Tunnel, its DNS records, and its remote ingress configuration. The zone and
Tunnel have already been created. The `hello.boopernet.dev` route now targets
`http://hello:8000` on the shared Podman network. The Terraform configuration
can also provision Cloudflare Access for the hello route, using GitHub login
and an email allowlist.

## Run the test service

The app and connector run in separate terminals. Start the hello app from its
repo:

```sh
cd ../hello
podman compose up --build
```

Start the connector from `infra/podman`:

```sh
cd ../infra/podman
podman compose up
```

With both running and after the Access changes are applied, visit
<https://hello.boopernet.dev>. Until then, the test endpoint remains public.
Both processes run in the foreground and stop with Ctrl+C. For Podman
installation, shared network, and Tunnel secret setup, see
[`podman/README.md`](./podman/README.md).

## Set up GitHub Access

The Access application, GitHub identity-provider configuration, and email
allowlist policy are managed by Terraform. Before the first apply:

1. In Cloudflare Zero Trust, open **Settings → Team name and domain** and note
   the team name.
2. In GitHub, open **Settings → Developer settings → OAuth Apps → New OAuth
   App**. Set the homepage URL to
   `https://<team-name>.cloudflareaccess.com` and the callback URL to
   `https://<team-name>.cloudflareaccess.com/cdn-cgi/access/callback`.
3. Save the GitHub OAuth App's client ID and generate a client secret. Store
   both in Proton Pass.
4. Create a replacement Cloudflare API token that retains the existing zone,
   DNS, and Tunnel permissions used by this Terraform configuration and adds
   account-scoped **Access: Apps and Policies Read/Write** and **Access:
   Organizations, Identity Providers, and Groups Read/Write**. Update the
   existing Cloudflare API token field in Proton Pass so the URI in `.env`
   continues to resolve to the new token.
5. Add the OAuth client ID and a Proton Pass URI for its secret to the ignored
   `.env` file:

   ```dotenv
   TF_VAR_github_oauth_client_id=your-github-oauth-client-id
   TF_VAR_github_oauth_client_secret=pass://SHARE_ID/ITEM_ID/Client%20secret
   ```

6. Add your GitHub account's email address to `access_allowed_emails` in the
   ignored `terraform.tfvars` (and in the `ACCESS_ALLOWED_EMAILS` CI secret). Add one entry for each permitted user. The email
   must be available to Cloudflare through the GitHub authorization.
7. Protect Terraform state before applying. The GitHub OAuth client secret
   is stored in state, which lives in the private R2 bucket (see "Credentials
   and state").
8. Run `umask 077` and then `pass-cli run --env-file .env -- terraform plan`.
   Review that it creates the GitHub identity provider and Access application.
   Apply only after confirming the plan.
9. In Cloudflare Zero Trust, open **Integrations → Identity providers**, select
   the GitHub provider, and use **Test** to verify it. If the test succeeds,
   no separate **Finish setup** step is needed.
10. Test from a private browser window. Only allowlisted GitHub email addresses
   should be admitted.

The app currently enables GitHub as its login method. Additional methods, such
as email one-time PIN, can be added later by configuring another identity
provider and allowing it in the Access application's `allowed_idps`.

## phone-remote control route

`control.boopernet.dev` serves the iPhone touchpad from the `phone-remote`
repo. Its Access application (`cloudflare_zero_trust_access_application.control`)
uses the same GitHub login and email allowlist as hello, with a 12-hour
session. The service verifies the Access JWT itself, so it needs the
application's AUD tag (`terraform output -raw control_access_aud`).

Add the route in `config.auto.tfvars` in the same apply that creates the Access
application, so the hostname is never public:

```hcl
tunnel_routes = {
  hello   = { service = "http://hello:8000" }
  control = { service = "http://control:8080" }
}
```

Only the browser endpoint is routed. The Mac agent connects to the
container on `127.0.0.1:8765`, which is never routed through the Tunnel.

## Workbench control route

`workbench.boopernet.dev` serves the Workbench control plane from
`workbench/control/`. It has its own Access application
(`cloudflare_zero_trust_access_application.workbench`): same GitHub login and
email allowlist, 12-hour session. The control plane holds the Podman socket,
so it never shares an application with another service. It verifies the
Access JWT against `terraform output -raw workbench_access_aud`.

The route (`workbench = { service = "http://workbench-control:8080" }`) is
added in the same apply as the Access application.

## FlowState route

`flowstate.boopernet.dev` serves the FlowState TM threat modeling editor from
the `flowstate-tm` repo, released through `BooperNet/deploy`. Its Access
application (`cloudflare_zero_trust_access_application.flowstate`) uses the
same GitHub login and email allowlist, with a 12-hour session. It stores
threat models and users' encrypted GitHub tokens, so it doesn't share an
application. The service verifies the Access JWT against
`terraform output -raw flowstate_access_aud` (Podman secret
`flowstate_access_aud`).

The route (`flowstate = { service = "http://flowstate:8080" }`) is added in the
same apply as the Access application.

## Workbench previews (`*.boopernet.dev`)

`pv-<name>.boopernet.dev` shows a workbench's web server (see the workbench
repo's README, "Previews"). Every subdomain without its own route goes to
`preview_service` (the preview router), after the named routes:

- a wildcard CNAME, created after the Access application;
- a wildcard Access application
  (`cloudflare_zero_trust_access_application.previews`): same GitHub login and
  email allowlist, 12-hour session. Named routes keep their own, more specific
  applications. Any other subdomain is behind this one, so a new route is
  never public by accident. **A public site needs its own Access application
  with a bypass policy.** The apex (`boopernet.dev`) isn't covered;
- `origin_request.access` on the wildcard route, so cloudflared checks the
  Access token too.

Each preview sidecar verifies the JWT against
`terraform output -raw preview_access_aud`, stored as the Podman secret
`wb_preview_access_aud` (`bin/wb secret preview-access-aud` in workbench).
Set `preview_service = null` to remove all three.

## Friends (`lab-tabletop.boopernet.dev`)

The tabletop game has its own Access application
(`cloudflare_zero_trust_access_application.tabletop`) with two login methods:
GitHub, and a one-time PIN mailed to the address. It allows
`access_allowed_emails` plus `access_friend_emails`. Friends get nothing else:
every other application allows only `access_allowed_emails`.

To add or remove a friend, edit `access_friend_emails` in `terraform.tfvars`
and the `ACCESS_FRIEND_EMAILS` CI secret (same HCL list), then apply. Removing
an email doesn't end a signed-in session; revoke it in the Zero Trust
dashboard.

The lab preview sidecar verifies this application's token
(`terraform output -raw tabletop_access_aud`):

```bash
bin/wb secret lab-shared-aud      # in workbench; paste the AUD
bin/wb lab-preview on --shared tabletop
```

## Modify published services

Each app repo owns its `Containerfile` and Compose service. Connect services
that Cloudflare should reach to the shared external `boopernet-tunnel` network.
Use the service's network name and container port as the Terraform origin, not
`127.0.0.1` (which would refer to the connector container).

Edit `tunnel_routes` in the committed `config.auto.tfvars`, in a PR. Each map
key becomes a subdomain of `boopernet.dev`:

```hcl
tunnel_routes = {
  hello = {
    service = "http://hello:8000"
  }
  app = {
    service = "http://my-app:3000"
  }
}
```

Adding a key creates a proxied DNS CNAME and matching ingress route. The PR
gets a plan comment; merging applies it after approval (see "CI/CD"). To
preview locally from this directory:

```sh
umask 077
pass-cli run --env-file .env -- terraform plan
```

Review the plan before applying. Routes are public unless you separately
configure Cloudflare Access. Removing a route removes its DNS record and
updates the ingress config. The Tunnel config resource cannot be destroyed by
Terraform; deleting that resource or the Tunnel may require manual cleanup in
Cloudflare.

## Credentials and state

- `.env` contains Proton Pass URIs for the Cloudflare API token and GitHub OAuth
  client secret, not the secrets themselves. `pass-cli run` resolves them for
  Terraform.
- `config.auto.tfvars` (committed) holds the account ID and service routes.
  `terraform.tfvars` (gitignored) holds only `access_allowed_emails`, which is
  marked `sensitive` so plans redact it. Never put credentials in either.
- Terraform state lives in the private Cloudflare R2 bucket
  `boopernet-tfstate` at `infra/terraform.tfstate` (see `backend.tf`). Keep
  public access and custom domains off for that bucket. `.env` supplies the
  backend settings:

  ```dotenv
  AWS_ENDPOINT_URL_S3=pass://SHARE_ID/ITEM_ID/endpoint
  AWS_ACCESS_KEY_ID=pass://SHARE_ID/ITEM_ID/Access%20Key%20ID
  AWS_SECRET_ACCESS_KEY=pass://SHARE_ID/ITEM_ID/Secret%20Access%20Key
  ```

  These point at the `BooperNet R2 Token` item. The bucket is in the EU
  jurisdiction, so the endpoint is `https://ACCOUNT_ID.eu.r2.cloudflarestorage.com`.

  Use an R2 API token scoped to that bucket with Object Read & Write only.
  Still run `umask 077` before Terraform commands, since plan files and any
  local state backups are written with your umask.
- State contains the GitHub OAuth client secret. It no longer contains the
  Tunnel token: Terraform doesn't read it (that API needs Tunnel Edit, which
  the read-only CI token lacks). The token lives only in Proton Pass; to get
  it again, use **Zero Trust → Networks → Tunnels → boopernet-local** in the
  dashboard. Terraform's `sensitive` marking hides values in output; it does
  not encrypt state. Never commit state files.
- The backend locks state with a lock file next to it (`use_lockfile`), so a
  local run and a CI apply can't write at the same time.

## CI/CD

`.github/workflows/terraform.yml` runs when `.tf`, `.tfvars`, the lock file or
the workflow changes:

- **check** (every PR and push): `fmt -check`, `validate`. No secrets.
- **plan** (PRs from this repo, including Dependabot): read-only credentials,
  `-lock=false`, posts the plan as a PR comment. The repo is public, so the
  comment and job logs are public; sensitive values show as
  `(sensitive value)`.
- **apply** (push to `main`, or `gh workflow run terraform.yml`): runs in the
  `production` environment, which waits for approval and only accepts `main`.
  It re-plans, writes the plan to the job summary, and applies it.

Approve a waiting apply under **Actions → the run → Review deployments**.

Secrets use the same names at both levels; the `production` environment's
values override the repository's for the apply job.

| Secret | Repository + Dependabot (plan) | `production` environment (apply) |
| --- | --- | --- |
| `CLOUDFLARE_API_TOKEN` | Read-only token | Existing read/write token |
| `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` | R2 key, Object Read only | R2 key, Object Read & Write |
| `R2_ENDPOINT` | `https://ACCOUNT_ID.eu.r2.cloudflarestorage.com` | (inherited) |
| `OAUTH_CLIENT_ID`, `OAUTH_CLIENT_SECRET` | GitHub OAuth app | (inherited) |
| `ACCESS_ALLOWED_EMAILS` | HCL list, e.g. `["you@example.com"]` | (inherited) |

Dependabot PRs only see Dependabot secrets, so set the repository-level ones
there too. Local `terraform plan|apply` through `pass-cli` still works and
shares the same state and lock.
