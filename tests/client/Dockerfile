# SMB client used by tests/e2e.sh to log in to the image under test. Never
# published.
FROM alpine:3.25.0@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc

# hadolint ignore=DL3018
RUN apk add --no-cache samba-client

USER 65534:65534
ENTRYPOINT ["smbclient"]
