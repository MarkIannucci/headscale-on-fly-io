# Named stages so Dependabot can update each image: its PRs are what trigger a
# rebuild and deploy. Tags can be moved, so the digests decide what is pulled.
# Docker ignores the tag next to a digest; Dependabot updates both.
FROM ghcr.io/juanfont/headscale:v0.29.9@sha256:283bc78297214ae91da36c90ac0ee71c81a98afc2d47e0f4bd1eecde049ae1c8 AS headscale
FROM litestream/litestream:0.5.21@sha256:6b1f965e3f8d6bc6b8b6664f956526b340e10b5f7ae04dc2b51c9cbce097d1a1 AS litestream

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
