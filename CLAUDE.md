# timemachine

## Overview

A container image that serves a Samba share Macs can use as a network Time
Machine destination, advertised over mDNS by Avahi. It is a trimmed derivative
of `mbentley/docker-timemachine` (SMB variant only), rebuilt on a pinned
official Alpine image and published to `ghcr.io/chainringlabs/timemachine`.

## Tech Stack

- Language: POSIX shell (entrypoint, s6 run scripts), Bash (tests)
- Base: official `alpine`, pinned by version and digest
- Bundled software, all from Alpine packages: Samba, Avahi, dbus, s6
- CI: GitHub Actions with the shared `chainringlabs/ci` workflows, Renovate
  with the shared `chainringlabs/renovate-config` preset

## Commands

- `docker build -t timemachine:dev .` — Build the image
- `tests/e2e.sh timemachine:dev` — End-to-end test (needs only Docker)
- `shellcheck tests/e2e.sh src/entrypoint.sh src/s6/*/run src/s6/.s6-svscan/*` — Lint shell
- `docker run --rm -i hadolint/hadolint < Dockerfile` — Lint a Dockerfile
- `actionlint` — Lint workflows

## Architecture

- `Dockerfile` — Installs the packages, copies `src/` in, declares the health
  check. Single stage on purpose: nothing is compiled.
- `src/entrypoint.sh` — Runs as root at start: creates the backup user, sets
  its Unix and Samba passwords, writes `/etc/samba/smb.conf` and the Avahi
  service file, tests the volume for xattr support, then execs s6.
- `src/s6/` — One `run` script per supervised daemon: dbus, avahi (waits for
  the dbus socket), smbd, nmbd.
- `tests/e2e.sh` — Starts the image on a private Docker network and checks
  startup refusals, health, generated config, the mDNS record, and a real
  login and write from `tests/client` (an `smbclient` image).
- `examples/compose.yaml` — Example deployment with the password as a file.
- `.github/workflows/ci.yaml` — Workflow lint, hadolint and shellcheck, the
  end-to-end test, then the shared `docker-publish.yml` (build only on pull
  requests; publish, sign and attest on main, `v*` tags and the weekly run).
- `.github/workflows/ghcr-retention.yml` — Weekly prune of old image versions.
- `.github/renovate.json` — Extends the shared preset; do not override the
  cooldown here.

### Rules that are easy to break

- `src/entrypoint.sh` and `src/s6/` are upstream code under AGPL-3.0. Keep the
  notice at the top of the entrypoint, and when a change is made, add it to
  "What differs from upstream" in `README.md` with its date.
- There is no default password, and `timemachine` is refused. `tests/e2e.sh`
  checks both; do not reintroduce a fallback.
- The scripts under `src/` must keep their executable bit.
- Both Dockerfiles pin the same `alpine` tag and digest; Renovate raises them
  in one PR.
- Alpine package versions are deliberately not pinned (see the Dockerfile).
  The weekly scheduled run is what picks up Samba security updates, so do not
  remove the schedule.
- The image runs as root and is meant for host networking; both are required
  by Samba and mDNS, not oversights.
- The published image is `linux/amd64` only, because the shared publish
  workflow is. An arm64 host needs that workflow to gain multi-arch first.
- Not tested in CI: a real Mac running a Time Machine backup against the share.

## Environment Variables

All are container runtime settings, read by `src/entrypoint.sh`; the full table
is in `README.md`. The ones that matter most:

- `PASSWORD_FILE` or `PASSWORD` — required, no default
- `TM_USERNAME`, `TM_GROUPNAME`, `TM_UID`, `TM_GID`
- `SHARE_NAME`, `SHARE_PATH`, `VOLUME_SIZE_LIMIT`, `SET_PERMISSIONS`
- `EXTERNAL_CONF` — directory of per-user `.conf` files, sourced as shell

`tests/e2e.sh` takes the image name as its argument and reads no environment.
