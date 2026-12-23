# Named stages so Dependabot can update each image. Pin patch versions: its PRs
# are what trigger a rebuild and deploy.
FROM ghcr.io/juanfont/headscale:0.29.8 AS headscale
FROM litestream/litestream:0.5.21 AS litestream

# Wolfi's free tier has only a "latest" tag, so the digest is the version. Each
# rebuild carries the current package patches. Includes CA certificates.
FROM cgr.dev/chainguard/wolfi-base:latest@sha256:0832f44406b8c9adac5783a829e2cae1daa7a7f32f56e61135f13151995385fc

COPY --from=headscale /ko-app/headscale /usr/local/bin/headscale
COPY --from=litestream /usr/local/bin/litestream /usr/local/bin/litestream
COPY config.yaml /etc/headscale/config.yaml
COPY litestream.yml /etc/litestream.yml
COPY --chmod=755 start.sh /usr/local/bin/start.sh

EXPOSE 8080/tcp

CMD ["start.sh"]
