#!/bin/sh
# Patch and update what's running.
#
#   update.sh --check   Report available updates; change nothing.
#   update.sh           Pull each stack's repo (main only, fast-forward),
#                       rebuild with fresh base images, pull image-only
#                       stacks, recreate changed containers, prune.
#   update.sh --os      Same, but first upgrade the Podman machine OS
#                       (restarts the VM, so every container restarts).
#
# Never updates apps released through BooperNet/deploy, such as hello. It only
# makes sure that their recorded images are running.
# Never touches pinned image tags or Terraform. A newer cloudflared release
# is reported, and the tag bump goes through a PR in infra.
set -eu
. "$(dirname "$0")/common.sh"

MODE=apply
OS=0
for arg in "$@"; do
  case "$arg" in
    --check) MODE=check ;;
    --os) OS=1 ;;
    -h | --help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown argument: $arg" ;;
  esac
done

failed=0

# Prints "skip:<reason>" or "ok" for a stack's git checkout.
git_state() {
  dir="$WORKSPACE/$1"
  git -C "$dir" rev-parse --git-dir >/dev/null 2>&1 || { echo ok; return; }
  branch=$(git -C "$dir" symbolic-ref --short -q HEAD || echo detached)
  [ "$branch" = main ] || { echo "skip:on branch $branch, not main"; return; }
  [ -z "$(git -C "$dir" status --porcelain --untracked-files=no)" ] ||
    { echo "skip:uncommitted changes"; return; }
  echo ok
}

check_cloudflared() {
  current=$(grep -oE 'cloudflare/cloudflared:[0-9.]+' "$WORKSPACE/infra/podman/compose.yaml" | cut -d: -f2)
  latest=$(curl -fsS --max-time 10 \
    'https://hub.docker.com/v2/repositories/cloudflare/cloudflared/tags?page_size=25&ordering=last_updated' |
    grep -oE '"name":"[0-9]{4}\.[0-9]+\.[0-9]+"' | cut -d'"' -f4 | sort -V | tail -1) || latest=
  if [ -z "$latest" ]; then
    warn "could not look up the latest cloudflared tag"
  elif [ "$latest" = "$current" ]; then
    log "cloudflared: $current is current"
  else
    log "cloudflared: $current pinned, $latest available. Bump the tag in infra/podman/compose.yaml via a PR, then rerun update.sh"
  fi
}

ensure_machine

# --- Podman machine OS -------------------------------------------------------
if [ "$MODE" = check ] || [ "$OS" = 0 ]; then
  if os=$(podman machine os upgrade --dry-run 2>&1); then
    case "$os" in
      *"Updating OS"* | *"pdate available"*) log "machine OS: update available (run update.sh --os)" ;;
      *) log "machine OS: up to date" ;;
    esac
  else
    warn "machine OS check failed: $os"
  fi
else
  log "machine OS: upgrading (VM restarts)"
  podman machine os upgrade --restart || die "machine OS upgrade failed"
  ensure_machine
fi
ensure_restart_service
ensure_network

# --- Released apps ------------------------------------------------------------
# Only started, never updated: a new version needs an approved release.
if [ "$MODE" = apply ]; then
  up_releases || failed=1
fi

# --- Stacks -----------------------------------------------------------------
for s in $(stacks); do
  dir="$WORKSPACE/$s"
  state=$(git_state "$s")
  if git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
    git -C "$dir" fetch --quiet origin || warn "$s: git fetch failed"
  fi

  if [ "$MODE" = check ]; then
    if [ "$state" != ok ]; then
      log "$s: ${state#skip:}; update.sh would skip it"
    elif git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
      behind=$(git -C "$dir" rev-list --count HEAD..origin/main)
      log "$s: $behind commit(s) behind origin/main"
    fi
    continue
  fi

  if [ "$state" != ok ]; then
    warn "$s: ${state#skip:}; skipped (containers left running as they are)"
    continue
  fi

  if git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
    old=$(git -C "$dir" rev-parse HEAD)
    git -C "$dir" pull --quiet --ff-only origin main || { warn "$s: pull failed"; failed=1; continue; }
    new=$(git -C "$dir" rev-parse HEAD)
    if [ "$old" != "$new" ]; then
      log "$s: pulled $(git -C "$dir" rev-list --count "$old..$new") commit(s)"
      if git -C "$dir" diff --quiet "$old" "$new" -- mac-agent 2>/dev/null; then :; else
        log "$s: mac-agent changed; rebuild it with mac-agent/scripts/bundle.sh"
      fi
    fi
  fi

  log "$s: rebuilding with fresh base images"
  compose "$s" build --pull >/dev/null || { warn "$s: build failed"; failed=1; continue; }
  compose "$s" pull >/dev/null || { warn "$s: pull failed"; failed=1; continue; }
  compose "$s" up -d >/dev/null || { warn "$s: up failed"; failed=1; continue; }
done

check_cloudflared

if [ "$MODE" = apply ]; then
  podman image prune -f >/dev/null || true
  # Give health checks a moment, then show the result.
  sleep 5
  podman ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'
fi

[ "$failed" = 0 ] || die "one or more stacks failed to update"
log "done"
