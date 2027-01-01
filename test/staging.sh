#!/usr/bin/env bash
# End-to-end test against a deployed Fly app: two real Tailscale clients join
# through Fly's proxy and ping each other, then the machine restarts and both
# must reconnect. Only touches users whose names start with "e2e-".
#
# Usage: test/staging.sh APP
set -euo pipefail

app=${1:?usage: test/staging.sh APP}
url=https://$app.fly.dev
client_image=tailscale/tailscale:v1.106.6
run=e2e-$(date +%s)

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

machine=$(flyctl machine list -a "$app" --json | jq -r 'if length == 1 then .[0].id else empty end')
[ -n "$machine" ] || fail "expected exactly one machine"

# flyctl exits 0 even when the remote command fails, so check its exit code. When
# flyctl itself fails, Fly couldn't run the command or lost its result. That can
# happen on a healthy machine, so try again.
headscale() {
  local result attempt
  for attempt in 1 2 3; do
    if result=$(flyctl machine exec "$machine" "headscale $*" -a "$app" --json); then break; fi
    if [ "$attempt" = 3 ]; then
      echo "headscale $1 $2: flyctl failed 3 times" >&2
      return 1
    fi
    sleep 2
  done
  if [ "$(jq -r '.exit_code // 0' <<<"$result")" != 0 ]; then
    echo "headscale $1 $2 failed: $(jq -r '.stderr // ""' <<<"$result")" >&2
    return 1
  fi
  jq -r '.stdout // ""' <<<"$result"
}

remove_test_data() {
  local id
  for id in $(headscale nodes list -o json | jq -r '.[]? | select(.user.name | startswith("e2e-")) | .id'); do
    headscale nodes delete --identifier "$id" --force >/dev/null
  done
  for id in $(headscale users list -o json | jq -r '.[]? | select(.name | startswith("e2e-")) | .id'); do
    headscale users destroy --identifier "$id" --force >/dev/null
  done
}

cleanup() {
  local status=$?
  trap - EXIT
  if [ "$status" != 0 ]; then
    for c in a b; do docker logs --tail 20 "$run-$c" 2>&1 || true; done
  fi
  docker rm -fv "$run-a" "$run-b" >/dev/null 2>&1 || true
  docker network rm "$run" >/dev/null 2>&1 || true
  if ! remove_test_data; then
    echo "FAIL: could not remove test data" >&2
    status=1
  fi
  exit "$status"
}

wait_healthy() {
  for _ in $(seq 60); do
    if [[ $(curl -s --max-time 5 "$url/health" || true) == *pass* ]]; then return; fi
    sleep 1
  done
  fail "$url/health is not passing"
}

wait_online() {
  local online
  for _ in $(seq 30); do
    online=$(headscale nodes list -o json | jq --arg run "$run" '[.[]? | select(.user.name == $run and .online)] | length')
    if [ "$online" = 2 ]; then return; fi
    sleep 2
  done
  fail "both clients should be online, but $online are"
}

wait_healthy
trap cleanup EXIT
remove_test_data # left over from an interrupted run

echo "Connect two clients through Fly"
headscale users create "$run" >/dev/null
user=$(headscale users list -o json | jq -r --arg run "$run" '.[] | select(.name == $run) | .id')
key=$(headscale preauthkeys create --user "$user" --reusable --expiration 10m -o json | jq -r .key)
[ -n "$key" ] && [ "$key" != null ] || fail "no auth key was created"
docker network create "$run" >/dev/null
for c in a b; do
  docker run -d --name "$run-$c" --hostname "$run-$c" --network "$run" \
    -e TS_AUTHKEY="$key" -e TS_USERSPACE=true -e TS_EXTRA_ARGS="--login-server=$url" \
    "$client_image" >/dev/null
done
wait_online
docker exec "$run-a" tailscale ping -c 5 --timeout 5s "$run-b"

echo "Restart the machine"
flyctl machine restart "$machine" -a "$app" >/dev/null
wait_healthy
wait_online
docker exec "$run-a" tailscale ping -c 5 --timeout 5s "$run-b"
echo "PASS: data was restored and both clients reconnected"
