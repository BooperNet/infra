# Ops: autostart and updates

Apps released through [BooperNet/deploy](https://github.com/BooperNet/deploy)
(`hello`, `phone-remote` and `workbench`) aren't in `stacks.conf`. `up.sh` and
`update.sh` only run `deploy up` for them, which starts their recorded images and never fetches or
builds anything. A new version needs an approved release. The deployer must be
installed at `~/.local/share/boopernet-deploy/bin/deploy`. Without it, the
scripts still handle the other stacks, but exit with an error.

Scripts for the Podman stacks that run on this Mac. The stacks, in start
order, are listed in [`stacks.conf`](stacks.conf) as paths relative to the
BooperNet workspace root. Add a line there when a new service is exposed.

| Script | What it does |
| --- | --- |
| `up.sh` | Starts the Podman machine if it's stopped, turns on `podman-restart.service` in the VM, creates the `boopernet-tunnel` network if it's missing, and runs `podman compose up -d` for every stack. Containers with unchanged config and images are left alone, so it is safe to rerun. |
| `update.sh --check` | Reports available updates and changes nothing: the machine OS, commits behind `origin/main` for each stack, and a newer cloudflared release. |
| `update.sh` | For each stack checked out on a clean `main`: `git pull --ff-only`, rebuild with `--pull` (fresh base images, e.g. Alpine/Node/Python patch releases), pull image-only stacks, recreate whatever changed, and prune old images. |
| `update.sh --os` | Same, but upgrades the Podman machine OS first. The VM restarts, so every container restarts. |
| `install-deploy-agent.sh` | Installs the `dev.boopernet.deploy` LaunchAgent, which runs `deploy auto` every 5 minutes, so an approved release goes live by itself. `deploy pause` and `deploy resume` stop and start it. `--remove` uninstalls it. Log: `~/Library/Logs/BooperNet/deploy.log`. |
| `install-launchagent.sh` | Installs the `dev.boopernet.stack` LaunchAgent, which starts the Podman machine at login. `--remove` uninstalls it. |

## Autostart

```sh
infra/ops/install-launchagent.sh
```

Autostart has two parts:

1. **The VM.** The LaunchAgent runs `podman machine start` at login. It runs
   at login, not at boot, because the VM runs in your user session. Its log is
   `~/Library/Logs/BooperNet/machine-start.log`.
2. **The containers.** Inside the VM, Podman's own `podman-restart.service`
   starts every container that has a restart policy. `up.sh` and `update.sh`
   make sure it's turned on. Services set `restart: unless-stopped`, which
   also brings back a crashed container. A container you stop by hand
   (`podman compose down` or `podman stop`) stays stopped.

The agent doesn't run anything from this repo. macOS privacy protection
blocks launchd jobs from reading `~/Documents`, and this design doesn't depend
on where the workspace lives. Run `up.sh` once after adding a stack or after
`podman machine reset`, because only containers that exist get restarted.

The phone-remote Mac agent isn't a container: turn on *Launch at Login* in
its menu.

## Updating

```sh
infra/ops/update.sh --check   # what's available
infra/ops/update.sh           # apply app + base-image updates
infra/ops/update.sh --os      # also upgrade the Podman machine OS
```

What it doesn't do:

- **Pinned image tags.** cloudflared is pinned in `podman/compose.yaml`. When
  `--check` reports a newer release, bump the tag in a PR, merge it, then run
  `update.sh`.
- **Stacks on a branch or with uncommitted changes.** These are skipped with
  a warning, so a dev branch is never deployed by accident.
- **npm dependencies.** The container installs from `package-lock.json`, so
  dependency bumps go through a PR in that repo (`npm audit` first).
- **The Mac agent.** Releases only cover phone-remote's container. If a release
  changes `mac-agent/`, rebuild it from the released commit with
  `mac-agent/scripts/bundle.sh`. Nothing reminds you to do this.
- **The host.** Upgrade Podman itself with `brew upgrade podman podman-compose`,
  then run `update.sh --os` so the machine OS matches the client.
- **Terraform and secrets.** Not touched.
