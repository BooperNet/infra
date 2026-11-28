# Ops: autostart and updates

Scripts for the Podman stacks that run on this Mac. The stacks, in start
order, are listed in [`stacks.conf`](stacks.conf) as paths relative to the
BooperNet workspace root. Add a line there when a new service is exposed.

| Script | What it does |
| --- | --- |
| `up.sh` | Starts the Podman machine if it's stopped, creates the `boopernet-tunnel` network if it's missing, and runs `podman compose up -d` for every stack. Containers with unchanged config and images are left alone, so it is safe to rerun. |
| `update.sh --check` | Reports available updates and changes nothing: the machine OS, commits behind `origin/main` for each stack, and a newer cloudflared release. |
| `update.sh` | For each stack checked out on a clean `main`: `git pull --ff-only`, rebuild with `--pull` (fresh base images, e.g. Alpine/Node/Python patch releases), pull image-only stacks, recreate whatever changed, and prune old images. |
| `update.sh --os` | Same, but upgrades the Podman machine OS first. The VM restarts, so every container restarts. |
| `login.sh` | What the LaunchAgent runs at login. It starts the Podman machine and the existing containers of each stack. |
| `install-launchagent.sh` | Copies `login.sh` to `~/Library/Application Support/BooperNet/` and installs the `dev.boopernet.stack` LaunchAgent. `--remove` uninstalls it. |

## Autostart

```sh
infra/ops/install-launchagent.sh
```

The agent runs at login, not at boot, because the Podman machine VM runs in
your user session. Its log is `~/Library/Logs/BooperNet/stack-up.log`.

macOS privacy protection (TCC) blocks launchd jobs from reading `~/Documents`,
where this workspace lives. So the agent runs a copy of `login.sh`, and that
copy starts the containers that already exist. It never reads compose files.
Rerun `install-launchagent.sh` after changing `stacks.conf` or `login.sh`. If
containers are missing, for example after `podman machine reset`, the log says
so. Run `up.sh` from a terminal to fix it.

Services also set `restart: unless-stopped`, so a crashed container comes
back without waiting for the next login.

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
- **The Mac agent.** If a pull changes `phone-remote/mac-agent/`, the script
  prints a reminder to rebuild it with `mac-agent/scripts/bundle.sh`.
- **The host.** Upgrade Podman itself with `brew upgrade podman podman-compose`,
  then run `update.sh --os` so the machine OS matches the client.
- **Terraform and secrets.** Not touched.
