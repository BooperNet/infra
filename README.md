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
   ignored `terraform.tfvars`. Add one entry for each permitted user. The email
   must be available to Cloudflare through the GitHub authorization.
7. Protect Terraform state before applying. The current local state already
   contains the Tunnel token, and the GitHub OAuth client secret will also be
   stored in state. Use an encrypted remote backend or ensure the local state
   and backups are protected and never committed.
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

Add the route in `terraform.tfvars` in the same apply that creates the Access
application, so the hostname is never public:

```hcl
tunnel_routes = {
  hello   = { service = "http://hello:8000" }
  control = { service = "http://control:8080" }
}
```

Only the browser endpoint is routed. The Mac agent connects to the
container on `127.0.0.1:8765`, which is never routed through the Tunnel.

## Modify published services

Each app repo owns its `Containerfile` and Compose service. Connect services
that Cloudflare should reach to the shared external `boopernet-tunnel` network.
Use the service's network name and container port as the Terraform origin, not
`127.0.0.1` (which would refer to the connector container).

Edit `tunnel_routes` in the local, gitignored `terraform.tfvars`. Each map key
becomes a subdomain of `boopernet.dev`:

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

Adding a key creates a proxied DNS CNAME and matching ingress route. Preview and
apply changes from this directory:

```sh
umask 077
pass-cli run --env-file .env -- terraform plan
pass-cli run --env-file .env -- terraform apply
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
- `terraform.tfvars` contains the account ID, allowed email addresses, and
  service routes. It is gitignored; do not put credentials in it.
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
- State contains the Tunnel token and will contain the GitHub OAuth client
  secret after Access is applied. Terraform's `sensitive` marking hides values
  in output; it does not encrypt state. FileVault protects the Mac's disk at
  rest, but not access by processes running in your logged-in account. Keep
  backups encrypted too, and never commit state files.
- The backend does not lock state. That's fine while one person runs
  Terraform from one machine; revisit before running Terraform in CI.
