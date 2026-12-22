#!/usr/bin/env bash
# Checks that headscale survives losing its machine: hard-kill it, start a new
# container with an empty disk, and confirm the data came back from the bucket.
# Also checks that it refuses to start when the bucket can't be reached.
#
# Usage: test/recovery.sh IMAGE
set -euo pipefail

image=${1:?usage: test/recovery.sh IMAGE}
s3_image=versity/versitygw:v1.12.0
run=headscale-test-$$

cleanup() {
  docker rm -fv "$run-s3" "$run-app" "$run-unreachable" >/dev/null 2>&1 || true
  docker network rm "$run" >/dev/null 2>&1 || true
}
trap cleanup EXIT

fail() {
  echo "FAIL: $1" >&2
  docker logs --tail 40 "$2" >&2 || true
  exit 1
}

running() { [ "$(docker inspect -f '{{.State.Running}}' "$1")" = true ]; }
headscale() { docker exec "$run-app" headscale "$@"; }

key=$(docker run --rm "$image" headscale generate private-key 2>/dev/null | tail -n 1)

# start NAME S3_HOST
start() {
  docker run -d --name "$1" --network "$run" --memory 256m \
    -e FLY_APP_NAME=headscale-test \
    -e BUCKET_NAME=headscale-test \
    -e AWS_ACCESS_KEY_ID=testkey \
    -e AWS_SECRET_ACCESS_KEY=testsecret \
    -e LITESTREAM_ENDPOINT="http://$2:7070" \
    -e HEADSCALE_NOISE_PRIVATE_KEY="$key" \
    "$image" >/dev/null
}

start_app() {
  start "$run-app" "$run-s3"
  for _ in $(seq 60); do
    health=$(docker exec "$run-app" wget -qO- http://127.0.0.1:8080/health 2>/dev/null || true)
    if [[ $health == *pass* ]]; then
      return
    fi
    running "$run-app" || fail "headscale exited during startup" "$run-app"
    sleep 0.5
  done
  fail "headscale did not become healthy" "$run-app"
}

docker network create "$run" >/dev/null
docker run -d --name "$run-s3" --network "$run" --entrypoint sh "$s3_image" -c \
  'mkdir -p /tmp/s3/headscale-test && exec versitygw --access testkey --secret testsecret --region auto posix /tmp/s3' >/dev/null

# Litestream retries before giving up, so let this run alongside the main test.
start "$run-unreachable" "$run-nowhere"

echo "First start, empty bucket"
start_app
headscale users create survivor
sleep 3 # Litestream uploads changes every second.

echo "Hard kill, then a new container with an empty disk"
docker kill "$run-app" >/dev/null
docker rm -v "$run-app" >/dev/null
start_app
users=$(headscale users list -o json)
[[ $users == *'"survivor"'* ]] || fail "the user was not restored" "$run-app"
echo "PASS: data restored from the bucket"

for _ in $(seq 90); do
  running "$run-unreachable" || break
  sleep 1
done
if running "$run-unreachable"; then
  fail "still running with an unreachable bucket" "$run-unreachable"
fi
if [ "$(docker inspect -f '{{.State.ExitCode}}' "$run-unreachable")" = 0 ]; then
  fail "exited successfully with an unreachable bucket" "$run-unreachable"
fi
logs=$(docker logs "$run-unreachable" 2>&1)
if grep -q 'starting headscale' <<<"$logs"; then
  fail "started headscale with an unreachable bucket" "$run-unreachable"
fi
grep -q 'restore failed' <<<"$logs" || fail "stopped for an unexpected reason" "$run-unreachable"
echo "PASS: refuses to start with an unreachable bucket"
