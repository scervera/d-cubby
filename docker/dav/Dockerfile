# The dav service: Caddy with the WebDAV module (vendored and patched, see
# caddy-webdav/README.md). It serves network drops into watched folders behind the main
# Caddy at /dav/, asking Rails (GET /api/v1/dav/authorize) before every request.
#
# The image also carries dcubby-bonjour (bonjour/), which the bonjour service runs to announce
# the server on the local network.
#
#   docker build -t d-cubby-dav docker/dav
FROM caddy:2-builder AS build
COPY caddy-webdav /src/caddy-webdav
RUN xcaddy build --with github.com/mholt/caddy-webdav=/src/caddy-webdav
COPY bonjour /src/bonjour
RUN cd /src/bonjour && CGO_ENABLED=0 go test ./... && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /usr/bin/dcubby-bonjour .

FROM caddy:2
COPY --from=build /usr/bin/caddy /usr/bin/caddy
COPY --from=build /usr/bin/dcubby-bonjour /usr/bin/dcubby-bonjour
COPY Caddyfile /etc/caddy/Caddyfile
# Uploads are written as uid 1000, the API's user, so the scanner can delete them after
# import. /drops exists here so that a new drops volume starts owned by that user.
RUN mkdir -p /drops /home/caddy && chown 1000:1000 /drops /home/caddy
ENV XDG_DATA_HOME=/home/caddy XDG_CONFIG_HOME=/home/caddy
USER 1000:1000
EXPOSE 8080
