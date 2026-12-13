# Pass authenticated identity to an application

From the repository root, after `make`:

```sh
docker compose -f compose.yaml -f examples/reverse-proxy/compose.yaml up -d
# Visit https://localhost:8443/app/ with a client certificate.
docker compose -f compose.yaml -f examples/reverse-proxy/compose.yaml down
```

The original SSI demonstration is still at `/`. At `/app/`, NGINX terminates
TLS (enforcing client-cert) and sends a new HTTP request to a second NGINX
container. That container runs the same NGINX image with [a tiny HTTP
server](backend.conf) that prints the headers it received. A real application
would presumably be more involved.

The typical NGINX `add_header` directives send **response** headers to the browser.
Here [app.conf](app.conf) uses `proxy_set_header` to send **request** headers
to the backend. It forwards no original request headers. If your application
needs cookies, content type, etc., then you must explicitly decide what to pass
through, but that’s a normal challenge with apps behind reverse proxies and is
not any different with CAC.

The two containers share a network namespace and the app listens only on its
loopback address. It is not otherwise accessible, except through the main NGINX
server. It is very important that the app only accepts identity assertions from
a trusted proxy; for a remote application, protect the upstream hop and
authenticate the proxy (something not done in this example config!).

Headers alone aren't proof of identity. The app still needs to authorize the
[authenticated user](../../docs/client-policy.md). In many realistic systems it
may even be required for the app to bypass the reverse proxy and directly
terminate TLS itself, if it needs to see the user’s full certificate. This is a
common requirement for systems handling user login like Keycloak. But note this
also moves a requirement to do revocation checking to the app which directly
handles the user’s certificate.
