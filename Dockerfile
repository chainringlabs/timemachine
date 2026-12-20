# Samba Time Machine target. Derived from mbentley/docker-timemachine (SMB
# variant); see README.md for what changed.
#
# Single stage: nothing is compiled, every binary comes from Alpine packages.
FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc

# Package versions are not pinned: Alpine removes old package versions from a
# release branch, so a pin breaks the build on the next Samba security update.
# The weekly CI rebuild picks those updates up.
# hadolint ignore=DL3018
RUN apk add --no-cache \
      attr \
      avahi \
      avahi-compat-libdns_sd \
      avahi-tools \
      dbus \
      s6 \
      samba-common-tools \
      samba-server \
 && touch /etc/samba/lmhosts \
 && rm -f /etc/samba/smb.conf /etc/avahi/services/*.service \
 && mkdir -p /var/run/dbus

COPY src/s6 /etc/s6
COPY src/entrypoint.sh /entrypoint.sh

# Runs as root: the entrypoint creates the backup user, smbd binds port 445 and
# switches to the connecting user's uid for each session.

EXPOSE 137/udp 138/udp 139/tcp 445/tcp

# smbd answers on its own messaging socket, so this holds for any SMB_PORT and
# also fails when smbd is running but stuck. Each check writes one "Received
# PING" line to the log, hence the long interval.
HEALTHCHECK --interval=60s --timeout=10s --start-period=30s --start-interval=5s --retries=3 \
    CMD ["smbcontrol", "smbd", "ping"]

LABEL \
    org.opencontainers.image.title="timemachine" \
    org.opencontainers.image.description="Samba-based Time Machine backup target" \
    org.opencontainers.image.source="https://github.com/chainringlabs/timemachine" \
    org.opencontainers.image.licenses="AGPL-3.0-only"

ENTRYPOINT ["/entrypoint.sh"]
CMD ["s6-svscan", "/etc/s6"]
