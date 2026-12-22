# headscale-on-fly-io

A small [headscale](https://headscale.net) server on [Fly.io](https://fly.io):
one machine with no volume. [Litestream](https://litestream.io) streams the
database to a Tigris bucket and restores it every time the machine starts.

- `config.yaml`: headscale settings
- `litestream.yml`: backup settings
- `start.sh`: restores state, then starts headscale
- `fly.toml`: Fly app settings

The app name appears in both `fly.toml` (`app`) and `config.yaml`
(`server_url`). Change them together.

## First deploy

    fly apps create headscale-on-fly-io
    fly storage create -a headscale-on-fly-io

`fly storage create` stores the bucket name and credentials as app secrets.
Next, generate the server's private key:

    docker run --rm ghcr.io/juanfont/headscale:0.29.8 generate private-key

Save it in a password manager, because Fly won't show a secret again and
replacing the key means reconnecting every device. Then:

    fly secrets set --stage HEADSCALE_NOISE_PRIVATE_KEY=<KEY>
    fly deploy --ha=false

**Never run more than one machine.** `--ha=false` stops Fly from adding a second
one, which would write to the same backup and could corrupt it.

## CI

Every pull request builds the image and runs `test/recovery.sh`, which kills the
server and checks that its data comes back from a bucket. To run it locally:

    docker build -t headscale-test . && test/recovery.sh headscale-test

Merging to `main` runs the test again and then deploys, which takes the server
down for about 10 seconds. Changes to docs alone don't deploy. The `FLY_API_TOKEN`
secret is limited to this app and expires after a year. To replace it:

    fly tokens create deploy -x 8760h | gh secret set FLY_API_TOKEN

## Recovery

If the machine is lost, run `fly deploy --ha=false` again. If the bucket can't
be reached, headscale refuses to start rather than starting empty. Changes from
the last second or so before a crash can be lost.

## Add a device

Create a user once, then a key for each device:

    fly ssh console -C "headscale users create home"
    fly ssh console -C "headscale users list"
    fly ssh console -C "headscale preauthkeys create --user <ID> --expiration 1h"

On the device:

    tailscale up --login-server https://headscale-on-fly-io.fly.dev --auth-key <KEY>

Devices can reach each other as `<hostname>.tailnet.internal`.

## Upgrading headscale

Upgrade one minor version at a time (0.29 to 0.30, not 0.29 to 0.31), because
headscale refuses to skip one. Read the
[changelog](https://github.com/juanfont/headscale/blob/main/CHANGELOG.md) first.

The bucket keeps a week of history. To save a copy of the database before
upgrading:

    fly ssh console -C "litestream restore -o /tmp/backup.sqlite /var/lib/headscale/db.sqlite"
    fly ssh sftp get /tmp/backup.sqlite
