# Follow Alpine releases intentionally. Rebuild with --pull --no-cache for updates.
# To try the official nginx:alpine image instead, adapt the package setup,
# configuration path (/etc/nginx/conf.d/) and entrypoint, then rerun make test.
FROM alpine:latest AS server

RUN apk add --no-cache nginx \
    && mkdir -p /run/nginx /etc/nginx/tls /www/data \
    && ln -sf /dev/stdout /var/log/nginx/access.log \
    && ln -sf /dev/stderr /var/log/nginx/error.log

# The server certificate and key are mounted at runtime, not built in.
COPY default.conf /etc/nginx/http.d/default.conf
COPY ocsp.conf    /etc/nginx/revocation.conf
COPY index.html   /www/data/index.html

EXPOSE 443/tcp

ENTRYPOINT ["/usr/sbin/nginx", "-g", "daemon off;"]

# Tests stop at the server stage and mount a disposable CA instead.
FROM server
COPY DoDRoots.crt /etc/nginx/
