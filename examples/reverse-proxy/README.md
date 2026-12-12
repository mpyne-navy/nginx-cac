# Pass authenticated identity to an application

From the repository root, after `make`:

```sh
docker compose -f compose.yaml -f examples/reverse-proxy/compose.yaml up -d
# Visit https://localhost:8443/app/ with a client certificate.
docker compose -f compose.yaml -f examples/reverse-proxy/compose.yaml down
```

The original SSI demonstration is still at `/`. At `/app/`, NGINX terminates
mTLS and sends a new HTTP request to a second container. To avoid needing an
application framework, that container runs the same image with [a tiny HTTP
server](backend.conf) that prints the headers it received. It has no access to
the server key. The echo is for teaching only: don't expose personal data like
this in a real application.

The original `add_header` directives send **response** headers to the browser.
Here [app.conf](app.conf) uses `proxy_set_header` to send **request** headers
to the backend. It forwards no original request headers. If your application
needs cookies, content type, etc., explicitly decide what to pass through.
`make test` checks that client-supplied identity headers do not reach the app.

The two containers share a network namespace and the app listens only on its
loopback address. Don't publish a backend port or let untrusted workloads join
that namespace. The app must only accept these assertions from a trusted proxy;
for a remote application, protect the upstream hop and authenticate the proxy.
Headers alone aren't proof of identity. The app still needs to authorize the
[authenticated user](../../docs/client-policy.md).
