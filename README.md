# headscale-on-fly-io

A small [headscale](https://headscale.net) server on [Fly.io](https://fly.io):
one machine with no volume. [Litestream](https://litestream.io) streams the
database to a Tigris bucket and restores it every time the machine starts.

- `config.yaml`: headscale settings
- `litestream.yml`: backup settings
- `start.sh`: restores state, then starts headscale
- `fly.toml`: Fly app settings

The app name isn't in `fly.toml` or `config.yaml`. Staging and production share
those files, and the production name is kept out of this public repo. Replace
`<APP>` below with the name of your app.

## First deploy

    fly apps create <APP>
    fly storage create -a <APP>

`fly storage create` stores the bucket name and credentials as app secrets.
Next, generate the server's private key:

    docker run --rm ghcr.io/juanfont/headscale:0.29.8 generate private-key

Save it in a password manager, because Fly won't show a secret again and
replacing the key means reconnecting every device. Then:

    fly secrets set --stage -a <APP> HEADSCALE_NOISE_PRIVATE_KEY=<KEY>
    fly deploy --ha=false -a <APP>

**Never run more than one machine.** `--ha=false` stops Fly from adding a second
one, which would write to the same backup and could corrupt it.

## CI

Every pull request builds the image and runs `test/recovery.sh`, which kills the
server and checks that its data comes back from a bucket. To run it locally:

    docker build -t headscale-test . && test/recovery.sh headscale-test

Merging to `main` then:

1. Runs that test again.
2. Deploys to the staging app and runs `test/staging.sh`, which connects two
   Tailscale clients through Fly, restarts the machine and checks that both
   reconnect. The staging machine is then stopped.
3. Deploys to production, if everything passed. This takes the server down for
   about 10 seconds.

Dependabot opens a PR for each image update. Updates to the Wolfi base image are
merged and deployed automatically once the test passes; the rest wait for you. Any
still open after three days get a daily reminder comment.

Changes to docs alone don't deploy. The production job prints only pass or fail,
because these logs are public. For details, run `fly logs -a <APP>`.

The Fly tokens are each limited to one app and expire after a year. To replace
them:

    fly tokens create deploy -x 8760h -a <STAGING_APP> | gh secret set FLY_API_TOKEN
    fly tokens create deploy -x 8760h -a <APP> | gh secret set PROD_FLY_API_TOKEN --env production

The production app's name is in the `production` environment as `PROD_FLY_APP`.

## Recovery

If the machine is lost, run `fly deploy --ha=false -a <APP>` again. If the bucket can't
be reached, headscale refuses to start rather than starting empty. Changes from
the last second or so before a crash can be lost.

## Add a device

Create a user once, then a key for each device:

    fly ssh console -a <APP> -C "headscale users create home"
    fly ssh console -a <APP> -C "headscale users list"
    fly ssh console -a <APP> -C "headscale preauthkeys create --user <ID> --expiration 1h"

On the device:

    tailscale up --login-server https://<APP>.fly.dev --auth-key <KEY>

Devices can reach each other as `<hostname>.tailnet.internal`.

## Upgrading headscale

Upgrade one minor version at a time (0.29 to 0.30, not 0.29 to 0.31), because
headscale refuses to skip one. Read the
[changelog](https://github.com/juanfont/headscale/blob/main/CHANGELOG.md) first.

The bucket keeps a week of history. To save a copy of the database before
upgrading:

    fly ssh console -a <APP> -C "litestream restore -o /tmp/backup.sqlite /var/lib/headscale/db.sqlite"
    fly ssh sftp get -a <APP> /tmp/backup.sqlite
