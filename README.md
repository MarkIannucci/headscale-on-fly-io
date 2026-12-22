# headscale-on-fly-io

A small [headscale](https://headscale.net) server on [Fly.io](https://fly.io):
one machine, with its database and private key on a Fly volume.

- `config.yaml`: headscale settings
- `fly.toml`: Fly app settings
- `Dockerfile`: the official headscale image plus `config.yaml`

The app name appears in both `fly.toml` (`app`) and `config.yaml`
(`server_url`). Change them together.

## First deploy

    fly apps create headscale-on-fly-io
    fly deploy --ha=false

`--ha=false` matters: a second machine would get its own separate database.

## Add a device

Create a user once, then a key for each device:

    fly ssh console -C "/ko-app/headscale users create home"
    fly ssh console -C "/ko-app/headscale users list"
    fly ssh console -C "/ko-app/headscale preauthkeys create --user <ID> --expiration 1h"

On the device:

    tailscale up --login-server https://headscale-on-fly-io.fly.dev --auth-key <KEY>

Devices can reach each other as `<hostname>.tailnet.internal`.

## Upgrading headscale

Upgrade one minor version at a time (0.29 to 0.30, not 0.29 to 0.31), because
headscale refuses to skip one. Read the
[changelog](https://github.com/juanfont/headscale/blob/main/CHANGELOG.md) and
take a volume snapshot first:

    fly volumes list
    fly volumes snapshots create <VOLUME_ID>
