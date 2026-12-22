FROM ghcr.io/juanfont/headscale:0.29.8

COPY config.yaml /etc/headscale/config.yaml

EXPOSE 8080/tcp

# The base image's entrypoint is the headscale binary.
CMD ["serve"]
