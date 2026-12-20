# timemachine

A container image that turns a Linux host into a network Time Machine
destination for Macs, using Samba and Avahi (mDNS).

It is a trimmed, rebuilt derivative of
[mbentley/docker-timemachine](https://github.com/mbentley/docker-timemachine)
(SMB variant). See [What differs from upstream](#what-differs-from-upstream).

Image: `ghcr.io/chainringlabs/timemachine` (`linux/amd64`)

## Running it

[`examples/compose.yaml`](examples/compose.yaml) is a complete example. In short:

1. Pick a directory on a filesystem that supports extended attributes (ext4,
   xfs, btrfs, zfs) and mount it at `/opt/<TM_USERNAME>`.
2. Put the backup password in a file and point `PASSWORD_FILE` at it. There is
   no default password; the container exits if none is set.
3. Use host networking so Macs can discover the share over mDNS.
4. On the Mac: System Settings → General → Time Machine → Add Backup Disk, and
   choose to encrypt the backup. With encryption on, the server only ever
   holds an encrypted disk image.

The container log says whether the volume passed the extended-attribute test
and warns if the data path is inside the container instead of on a volume.

## Environment variables

| Variable | Default | Purpose |
|---|---|---|
| `PASSWORD_FILE` | none | Path to a file holding the backup user's password. Preferred. |
| `PASSWORD` | none | The password itself. Use only when a file is not possible; not both. |
| `TM_USERNAME` | `timemachine` | Backup user. The share's data lives in `/opt/<TM_USERNAME>`. |
| `TM_GROUPNAME` | `timemachine` | Backup user's group. |
| `TM_UID` / `PUID` | `1000` | uid of the backup user; match the owner of the host directory. |
| `TM_GID` / `PGID` | same as uid | gid of the backup user. |
| `SHARE_NAME` | `TimeMachine` | Name the Mac shows for the share. |
| `SHARE_PATH` | `/opt/<TM_USERNAME>` | Path of the share inside the container. |
| `VOLUME_SIZE_LIMIT` | `0` | Space Time Machine may use, in MiB. `0` is the whole volume. |
| `SET_PERMISSIONS` | `false` | `true` makes the share directory owned by the backup user, mode 770. |
| `TM_ENABLED` | `yes` | `no` makes the share a plain SMB share, not a Time Machine one. |
| `EXTRA_SHARES` | none | Extra plain shares: comma-separated `name:/path` pairs. |
| `EXTERNAL_CONF` | none | Directory of `*.conf` files, one per user, for several backup users. Each file is sourced as shell. |
| `ADVERTISED_HOSTNAME` | container hostname | Name advertised over mDNS. |
| `MIMIC_MODEL` | `TimeCapsule8,119` | Device model advertised; sets the icon the Mac shows. |
| `WORKGROUP` | `WORKGROUP` | SMB workgroup. |
| `SMB_PORT` | `445` | Port smbd listens on. |
| `CUSTOM_SMB_PROTO` | `SMB2` | Samba `server min protocol`. |
| `CUSTOM_SMB_AUTH` | `no` | Samba `ntlm auth`. |
| `HIDE_SHARES` | `no` | `yes` hides shares a user cannot read. |
| `SMB_VFS_OBJECTS` | `fruit streams_xattr` | Samba `vfs objects`. |
| `SMB_INHERIT_PERMISSIONS` | `no` | Samba `inherit permissions`. |
| `SMB_NFS_ACES` | `no` | Samba `fruit:nfs_aces`. |
| `SMB_METADATA` | `stream` | Samba `fruit:metadata`. |
| `IGNORE_DOS_ATTRIBUTES` | `false` | `true` stops Samba storing DOS attributes. |
| `CUSTOM_SMB_CONF` | `false` | `true` uses an `smb.conf` you mount at `/etc/samba/smb.conf`. |
| `CUSTOM_USER` | `false` | `true` skips user creation; mount your own `/etc/passwd`, `/etc/group`, `/etc/shadow`. |
| `DEBUG_LEVEL` | `1` | Samba debug level for smbd and nmbd. |

## What differs from upstream

Taken from upstream commit `ca169df` (2026-04-07) and changed on 2026-12-20:

- **Base image**: official `alpine`, pinned by version and digest, in place of
  the upstream author's own `mbentley/alpine:latest`.
- **No default password**: upstream falls back to `timemachine`. Here the
  container exits when no password is set, and when it is set to `timemachine`.
- **No AFP**: the netatalk image, its Dockerfile and that half of the
  entrypoint are removed. Only SMB remains.
- **Health check**: the image declares one (`smbcontrol smbd ping`); the
  upstream SMB image has none.
- **Multi-user fix**: `PASSWORD_FILE` is cleared between `EXTERNAL_CONF` files,
  so one user's password file cannot be applied to the next user.
- Not carried over: the upstream Docker Hub tag pruning script and the
  Kubernetes and AFP compose examples.

Everything else in `src/` is upstream's code.

## Verifying the image

Images are built, signed and attested by the shared
[`chainringlabs/ci`](https://github.com/chainringlabs/ci) publish workflow.

```sh
gh attestation verify oci://ghcr.io/chainringlabs/timemachine:latest \
  --repo chainringlabs/timemachine \
  --signer-workflow chainringlabs/ci/.github/workflows/docker-publish.yml

cosign verify ghcr.io/chainringlabs/timemachine:latest \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-identity-regexp '^https://github\.com/chainringlabs/ci/\.github/workflows/docker-publish\.yml@' \
  --certificate-github-workflow-repository chainringlabs/timemachine
```

## Development

```sh
docker build -t timemachine:dev .
tests/e2e.sh timemachine:dev
```

The test needs only Docker. It starts the image on a private network and logs
in from a second container with `smbclient`.

## License

[AGPL-3.0](LICENSE), the license of the upstream project. Copyright of the
upstream code remains with Matt Bentley and the upstream contributors.
