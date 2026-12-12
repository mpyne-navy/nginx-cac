# OCSP for client certificates

After `make`, from the repository root:

```sh
docker compose -f compose.yaml -f examples/ocsp/compose.yaml up -d
docker compose logs -f nginx
# After testing:
docker compose -f compose.yaml -f examples/ocsp/compose.yaml down
```

Try the same authentication certificate at <https://localhost:8443/> first
without and then with this overlay. Start a fresh browser session between
tests. Use only where permitted: the server sends the issuer identifier and
certificate serial number to the responder. Don't post identities, serials,
certificates or raw logs when reporting results.

* `ssl_ocsp leaf` checks the end-entity certificate, **not the issuing CAs**.
  It isn't `ssl_stapling`, which concerns the server's own certificate.
  To check the chain, evaluate `ssl_ocsp on` with your actual issuers.
  Some intermediates in bundle 5.14 lack an OCSP URI. A local
  [CRL configuration](../crl/) is another option.
* NGINX uses the OCSP URI in the certificate's Authority Information Access
  extension. Check for an HTTP OCSP URI on the selected **client** certificate
  (e.g. `openssl x509 -in public-client.pem -noout -ocsp_uri`). Don't infer it
  from an intermediate. The local test confirms that a client without an
  OCSP URI is rejected with this overlay. Allow DNS and HTTP access to approved responders;
  restrict outbound access appropriately. The example uses Compose's embedded
  DNS and IPv4. Adapt the resolver to your network.
* An uncached check depends on a reachable responder and an acceptable signed
  response. Failures can delay or deny access even for a valid client. The
  resolver timeout only bounds DNS, not the whole check. Cached good status
  can continue working during an outage; account for cache freshness and
  existing connections in your revocation policy.

`make test` runs an OpenSSL responder on the test network with its own
delegated OCSP signing certificate, not the CA key. It checks good, revoked,
cached and uncached outage cases. This does not test the actual DoD responder,
its signer chain or your card's AIA.
