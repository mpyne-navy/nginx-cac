# What does a successful client check prove?

The client demonstrated control of a private key for a certificate that
NGINX/OpenSSL accepted for TLS client authentication under this trust set.
`make test` illustrates both sides: a server-only EKU is rejected but a
software-generated client key works. This is **not** proof of a specific
card, PIN entry on this connection, employment status or permission to use
an application.

## Why the sample doesn't filter on a name

* `DoDRoots.crt` includes more than just roots or ID issuers. Bundle 5.14
  includes `DOD SW`, `DOD ID`, `DOD EMAIL` and `DOD DERILITY` intermediates.
  Even the ID and EMAIL CA-81 certificates advertise overlapping policy OIDs.
  Inspect the **leaf** and the validated path, not just the CA's name.
* Removing an intermediate from the bundle isn't an issuer blocklist. A
  client can supply it and still chain to a trusted root. Changing which CA
  names are advertised to browsers is not an authorization policy either.
* OpenSSL checks suitability for client authentication, but rejecting a
  conflicting EKU is not the same as requiring a particular EKU to be present.
  NGINX's standard `$ssl_client_*` variables don't expose a validated set of
  certificate policy OIDs. Don't infer them from a subject or issuer regex.

## Before restricting access to CAC identities

Get the site's approved trust anchors, credential profiles (including any
required policies and EKUs), revocation requirements and rules for mapping
an identity to an account. Confirm which authentication credential the
browser selects. A local inspection of a **public** certificate can help:

```sh
openssl x509 -in public-client.pem -noout -ext extendedKeyUsage,certificatePolicies,authorityInfoAccess
```

Keep output local. Do not export private keys. For policy checks beyond
NGINX's built-in verification, use a trusted validator that can evaluate the
certificate and path against those requirements before granting access. Test
both accepted and disallowed credential profiles, plus renewal and issuer
rollover. An issuer/serial pair identifies a certificate, not a permanent
user account. Authorize access separately and deny unmapped identities.
