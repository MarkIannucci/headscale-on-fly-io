# Named stages so Dependabot can update each image: its PRs are what trigger a
# rebuild and deploy. Tags can be moved, so the digests decide what is pulled.
# Docker ignores the tag next to a digest; Dependabot updates both.
FROM ghcr.io/juanfont/headscale:v0.29.9@sha256:283bc78297214ae91da36c90ac0ee71c81a98afc2d47e0f4bd1eecde049ae1c8 AS headscale
FROM litestream/litestream:0.5.22@sha256:9993c02646f520be09e2c806b02abd96cd71fa44cfd8b281841d99202373b833 AS litestream

# Wolfi's free tier has only a "latest" tag, so the digest is the version. Each
# rebuild carries the current package patches. Includes CA certificates.
FROM cgr.dev/chainguard/wolfi-base:latest@sha256:b21adfae7b9dbb0d111b082ad484b38ec007d86b3bdc5b67b2bdeafbeebb82d1

COPY --from=headscale /ko-app/headscale /usr/local/bin/headscale
COPY --from=litestream /usr/local/bin/litestream /usr/local/bin/litestream
COPY config.yaml /etc/headscale/config.yaml
COPY litestream.yml /etc/litestream.yml
COPY --chmod=755 start.sh /usr/local/bin/start.sh

EXPOSE 8080/tcp

CMD ["start.sh"]
