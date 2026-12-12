# Checking client OCSP with a CAC

[Leaf OCSP](../../ocsp.conf) is built into the image. It checks the end-entity
certificate, **not the issuing CAs**. This is different from `ssl_stapling`,
which concerns the server's own certificate. `ssl_ocsp on` checks the chain;
evaluate it with your issuers first. Some intermediates in DoD bundle 5.14
lack an OCSP URI. [Local CRLs](../crl/) are another option.

## Verify the default on a cold start

1. Check the **client authentication certificate's** Authority Information
   Access (AIA) in the browser, or run `openssl x509 -in public-client.pem
   -noout -ocsp_uri` on the public certificate. NGINX needs an HTTP OCSP URI.
   `CA Issuers` identifies an issuer certificate, not a CRL. CRL locations
   are in the separate CRL Distribution Points extension.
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
`X-Client-Verified: SUCCESS` or elapsed time cannot tell you whether a particular
request caused a network lookup. If independent confirmation is needed, use
approved outbound network logs during the cold start to corroborate a connection
from the server to the advertised responder. Don't share raw request URLs or
logs: OCSP requests contain the certificate serial and issuer identifiers.

Allow DNS and HTTP access to approved responders; restrict outbound access
appropriately. The sample uses Docker's embedded DNS over IPv4. Adapt the
resolver outside Compose. The resolver timeout only bounds DNS, not the whole
check. An unavailable responder can delay or deny access. Cached good status
can continue working during an outage; account for freshness and existing
connections in your revocation policy.

## Isolated testing without OCSP

`make run-offline` replaces the revocation configuration with [ssl_ocsp
off](offline.conf). Chain verification still applies, but **revoked certificates
can be accepted**. This is never an automatic fallback. Use `make run` to
restore the default, or `make stop` to shut down.

`make test` requires no outside responder. It runs an OpenSSL responder with
a delegated signing credential on the test network. It checks good, revoked,
missing AIA, cached and uncached outage cases. It does not contact DISA.
