#!/bin/sh
# The machine has no volume: its disk is empty on every start. Put the private
# key back from a Fly secret, then restore the database from the bucket.
set -eu

: "${HEADSCALE_NOISE_PRIVATE_KEY:?secret is not set}"
: "${BUCKET_NAME:?secret is not set}"

# litestream.yml sets the endpoint; this variable would bypass Litestream's
# Tigris-specific settings.
unset AWS_ENDPOINT_URL_S3

# Fly sets FLY_APP_NAME on every machine.
export HEADSCALE_SERVER_URL="https://${FLY_APP_NAME:?is not set}.fly.dev"

umask 077
mkdir -p /var/lib/headscale
printf '%s' "$HEADSCALE_NOISE_PRIVATE_KEY" > /var/lib/headscale/noise_private.key
unset HEADSCALE_NOISE_PRIVATE_KEY

# Starts headscale only after the restore finishes. An empty bucket means a
# first start; an unreachable one is an error, so we never start blank by mistake.
exec litestream replicate -restore-if-db-not-exists -exec "headscale serve"
