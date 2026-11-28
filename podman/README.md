# Podman runtime

Terraform manages the Cloudflare Tunnel and routes. This directory runs the
single `cloudflared` connector container; application containers live in their
own repos and join the shared `boopernet-tunnel` network.

## One-time setup

Install Podman and its Compose provider, then initialize the Podman machine if
this is the first use:

```sh
brew install podman podman-compose
podman machine init
podman machine start
podman network create boopernet-tunnel
```

Create the Podman secret from the hidden Tunnel token in Proton Pass. Replace
the URI values with the item's share ID and item ID:

```sh
TUNNEL_TOKEN='pass://SHARE_ID/ITEM_ID/cloudflare_tunnel_token' \
  pass-cli run -- sh -c 'printf "%s" "$TUNNEL_TOKEN" | podman secret create tunnel_token -'
```

The token is streamed into Podman's secret store; it is not placed in this repo
or passed as a command-line argument.

## Run the services

For normal operation, use [`../ops`](../ops/README.md): `up.sh` starts every
stack (and runs at login via a LaunchAgent), and `update.sh` patches them. The
foreground commands below are for debugging.

From the hello repo, start the app in one terminal:

```sh
cd ../../hello
podman compose up --build
```

In another terminal, from this directory, start the Tunnel connector:

```sh
podman compose up
```

Both commands run in the foreground. Stop either with Ctrl+C. The connector
uses the `tunnel_token` Podman secret and the app is reachable at
`http://hello:8000` on the shared network. No container ports are published to
the host.

If rotating the Tunnel token, remove and recreate the Podman secret, then
restart the connector:

```sh
podman secret rm tunnel_token
TUNNEL_TOKEN='pass://SHARE_ID/ITEM_ID/cloudflare_tunnel_token' \
  pass-cli run -- sh -c 'printf "%s" "$TUNNEL_TOKEN" | podman secret create tunnel_token -'
```
