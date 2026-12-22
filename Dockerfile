# Named stages so Dependabot can update each image. Pin patch versions: its PRs
# are what trigger a rebuild and deploy.
FROM ghcr.io/juanfont/headscale:0.29.8 AS headscale
FROM litestream/litestream:0.5.21 AS litestream

FROM alpine:3.25.1
RUN apk add --no-cache ca-certificates

COPY --from=headscale /ko-app/headscale /usr/local/bin/headscale
COPY --from=litestream /usr/local/bin/litestream /usr/local/bin/litestream
COPY config.yaml /etc/headscale/config.yaml
COPY litestream.yml /etc/litestream.yml
COPY --chmod=755 start.sh /usr/local/bin/start.sh

EXPOSE 8080/tcp

CMD ["start.sh"]
