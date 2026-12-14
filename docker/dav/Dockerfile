# The dav service: Caddy with the WebDAV module (vendored and patched, see
# caddy-webdav/README.md). It serves network drops into watched folders behind the main
# Caddy at /dav/, asking Rails (GET /api/v1/dav/authorize) before every request.
#
#   docker build -t d-cubby-dav docker/dav
FROM caddy:2-builder AS build
COPY caddy-webdav /src/caddy-webdav
RUN xcaddy build --with github.com/mholt/caddy-webdav=/src/caddy-webdav

FROM caddy:2
COPY --from=build /usr/bin/caddy /usr/bin/caddy
COPY Caddyfile /etc/caddy/Caddyfile
# Uploads are written as uid 1000, the API's user, so the scanner can delete them after
# import. /drops exists here so that a new drops volume starts owned by that user.
RUN mkdir -p /drops /home/caddy && chown 1000:1000 /drops /home/caddy
ENV XDG_DATA_HOME=/home/caddy XDG_CONFIG_HOME=/home/caddy
USER 1000:1000
EXPOSE 8080
