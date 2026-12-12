FROM alpine:latest

RUN apk add --no-cache nginx \
    && mkdir -p /run/nginx /etc/nginx/tls /www/data \
    && ln -sf /dev/stdout /var/log/nginx/access.log \
    && ln -sf /dev/stderr /var/log/nginx/error.log

# The server certificate and key are mounted at runtime, not built in.
COPY DoDRoots.crt /etc/nginx/
COPY default.conf /etc/nginx/http.d/default.conf
COPY index.html   /www/data/index.html

EXPOSE 443/tcp

ENTRYPOINT ["/usr/sbin/nginx", "-g", "daemon off;"]
