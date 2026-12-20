#!/usr/bin/env bash
# End-to-end test of the Time Machine image.
#
#   tests/e2e.sh <image>
#
# Starts the image on a private Docker network and checks, from a second
# container, that a real SMB client can log in and write to the share. Nothing
# is published to the host and no host path is mounted.
set -euo pipefail

IMAGE="${1:?usage: tests/e2e.sh <image>}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

ID="tm-e2e-$$"
SERVER="${ID}-server"
CLIENT_IMAGE="${ID}-client"
WORK="$(mktemp -d)"
TEST_USER="backup"
TEST_SHARE="Backups"
# A throwaway value for this run only.
TEST_PASSWORD="$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')"

cleanup() {
  docker rm -f "${SERVER}" >/dev/null 2>&1 || true
  docker volume rm "${ID}" >/dev/null 2>&1 || true
  docker network rm "${ID}" >/dev/null 2>&1 || true
  docker image rm "${CLIENT_IMAGE}" >/dev/null 2>&1 || true
  rm -f "${WORK}/password" "${WORK}/out"
  rmdir "${WORK}" 2>/dev/null || true
}
trap cleanup EXIT

pass() { echo "ok   - $1"; }
fail() {
  echo "FAIL - $1" >&2
  if docker inspect "${SERVER}" >/dev/null 2>&1; then
    echo "----- server log -----" >&2
    docker logs "${SERVER}" >&2 2>&1 || true
  fi
  exit 1
}

smb() {
  docker run --rm --network "${ID}" "${CLIENT_IMAGE}" "$@"
}

# --- The entrypoint refuses to start without a password of the operator's own.

if docker run --rm "${IMAGE}" >"${WORK}/out" 2>&1; then
  fail "started with no password set"
fi
pass "refuses to start with no password"

if docker run --rm -e PASSWORD=timemachine "${IMAGE}" >"${WORK}/out" 2>&1; then
  fail "started with the upstream default password"
fi
grep -q "refusing to start with the password" "${WORK}/out" ||
  fail "default password was refused without the expected message"
pass "refuses the upstream default password"

# --- Start the server with the password in a file.

printf '%s' "${TEST_PASSWORD}" >"${WORK}/password"
docker build --quiet --tag "${CLIENT_IMAGE}" "${HERE}/client" >/dev/null
docker network create "${ID}" >/dev/null
docker volume create "${ID}" >/dev/null

docker create \
  --name "${SERVER}" \
  --network "${ID}" \
  --env TM_USERNAME="${TEST_USER}" \
  --env SHARE_NAME="${TEST_SHARE}" \
  --env PASSWORD_FILE=/password \
  --env SET_PERMISSIONS=true \
  --volume "${ID}:/opt/${TEST_USER}" \
  --tmpfs /run/samba \
  "${IMAGE}" >/dev/null
# Copied in rather than bind-mounted, so the test does not depend on which
# host paths the Docker daemon can see.
docker cp "${WORK}/password" "${SERVER}:/password" >/dev/null
docker start "${SERVER}" >/dev/null

status=""
for _ in $(seq 1 45); do
  status="$(docker inspect --format '{{.State.Health.Status}}' "${SERVER}")"
  [ "${status}" = "healthy" ] && break
  [ "$(docker inspect --format '{{.State.Running}}' "${SERVER}")" = "true" ] ||
    fail "server exited during startup"
  sleep 2
done
[ "${status}" = "healthy" ] || fail "server did not become healthy (status: ${status})"
pass "container reports healthy"

# --- Configuration the entrypoint generated.

docker logs "${SERVER}" >"${WORK}/out" 2>&1
grep -q "xattr test successful" "${WORK}/out" ||
  fail "xattr support test did not pass on the data volume"
pass "data volume supports extended attributes"

if grep -q "${TEST_PASSWORD}" "${WORK}/out"; then
  fail "the password appears in the container log"
fi
pass "password is not logged"

docker exec "${SERVER}" testparm -s >"${WORK}/out" 2>/dev/null ||
  fail "testparm rejects the generated smb.conf"
grep -q "fruit:time machine = yes" "${WORK}/out" ||
  fail "share is not marked as a Time Machine share"
grep -q "valid users = ${TEST_USER}" "${WORK}/out" ||
  fail "share is not restricted to the backup user"
pass "smb.conf is valid and defines a Time Machine share"

docker exec "${SERVER}" avahi-browse --terminate --resolve --parsable _adisk._tcp >"${WORK}/out" 2>&1 ||
  fail "avahi-browse failed"
grep -q "dk0=adVN=${TEST_SHARE}" "${WORK}/out" ||
  fail "share is not advertised over mDNS (_adisk._tcp)"
pass "share is advertised over mDNS"

# --- A real client.

smb "//${SERVER}/${TEST_SHARE}" --user "${TEST_USER}%${TEST_PASSWORD}" \
  --command "put /etc/hostname probe.txt; ls; del probe.txt" >"${WORK}/out" 2>&1 ||
  fail "client could not log in and write: $(cat "${WORK}/out")"
grep -q "probe.txt" "${WORK}/out" || fail "written file was not listed"
pass "client logs in, writes, lists and deletes"

if smb "//${SERVER}/${TEST_SHARE}" --user "${TEST_USER}%not-the-password" \
  --command "ls" >"${WORK}/out" 2>&1; then
  fail "client logged in with a wrong password"
fi
pass "wrong password is rejected"

if smb "//${SERVER}/${TEST_SHARE}" --no-pass --command "ls" >"${WORK}/out" 2>&1; then
  fail "client opened the share without credentials"
fi
pass "share cannot be opened without credentials"

echo "All checks passed."
