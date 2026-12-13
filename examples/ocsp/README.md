# Checking client OCSP with a CAC

[Leaf OCSP](../../ocsp.conf) is built into the image. “Leaf” means that NGINX
checks the end-entity (user) certificate, **not the issuing CAs**. `ssl_ocsp
on` would check the entire chain. This config may have used it, except that
some intermediates in DoD bundle 5.14 lack an OCSP URI. If you know the certs
you will care about use recent enough CAs then you should probably enable OCSP
checking for the entire chain.

[Local CRLs](../crl/) are another option, however the CRLs grow quite large
due to the frequent rotation of CACs, and this is expected to grow worse
as there is a broader trend towards reducing certificate lifetimes.

## Verify the default on a cold start

1. Check the **client authentication certificate's** Authority Information
   Access (AIA) for the user’s certificate in the browser (e.g.
   `chrome://certificate-manager/clientcerts` in Chrome or `about:certificate`
   in Firefox), or run `openssl x509 -in public-client.pem -noout -ocsp_uri` on
   the public certificate. NGINX needs an HTTP OCSP URI.
2. From the repository root, after `make`, start a fresh container to discard
   existing TLS connections and cached OCSP responses:

   ```sh
   docker compose up -d --no-build --force-recreate
   docker compose exec nginx nginx -T 2>&1 | grep -E '^[[:space:]]*(ssl_verify_client|ssl_ocsp|resolver )'
   make logs
   ```

   Look for `ssl_verify_client on;`, `ssl_ocsp leaf;` and the resolver in
   the configuration. `nginx -T` tests and prints configuration on disk;
   it doesn't query the responder.
3. Visit <https://localhost:8443/> with the authentication credential. With
   this configuration, the first successful page load on a fresh container
   requires a good OCSP result. Later requests may reuse the TLS connection
   or a cached result. `make stop` removes the container.

NGINX doesn't normally log each successful OCSP lookup. HTTP 200 alone,
`X-Client-Verified: SUCCESS` or elapsed time cannot tell you whether a
particular request caused a network lookup. If independent confirmation is
needed, you’ll have to do network logging (good luck) or run a debug version of
NGINX to see if it outputs this information over the logs.

If you’re running this in a homelab or something, ensure that DNS and HTTP
access to the appropriate responders is allowed. The sample uses Docker's
embedded DNS over IPv4, different configurations will be needed in other NGINX
hosts. Note that the configured resolver timeout only bounds DNS, not the whole
check, in particular an unavailable responder can delay or deny access.

If an OCSP outage does occur, cached good status can continue working, but
consider how long this can be configured to be cached, since a revocation would
imply the user has lost DoD affiliation (at least through that CAC), policy
would normally dictate a relatively short cache period. However this must be
balanced against mission impact that may result from an external system going
down, however unlikely this may be.

## Isolated testing without OCSP

`make run-offline` replaces the revocation configuration with [ssl\_ocsp
off](offline.conf). Chain verification still applies, but **revoked certificates
can be accepted**. This config is never run automatically or as a default. Use
`make run` to restore the default, or `make stop` to shut down.

`make test` requires no outside responder. It runs an OpenSSL responder with
a delegated signing credential on the test network. It checks good, revoked,
missing AIA, cached and uncached outage cases. It does not contact any
DoD servers.
