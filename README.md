# Client certificate authentication with NGINX and the DoD PKI

A small, reproducible example of using stock NGINX as the TLS termination
point for a site accessed with a Common Access Card (CAC). No special NGINX
module, application framework or dedicated appliance is required.

The core of [default.conf](default.conf) is three directives:

```nginx
ssl_verify_client on;
ssl_verify_depth 4;
ssl_client_certificate /etc/nginx/DoDRoots.crt;
```

NGINX requires a client certificate, verifies its chain against the DoD trust
bundle and [checks the client leaf via OCSP](ocsp.conf) by default. The sample
uses TLS 1.2/1.3, HTTP/2 and server-side includes (SSI). It's intended for DoD
PKI clients including CACs, not a specific card profile. Authentication doesn't
authorize a user to access an application. See [client policy](docs/client-policy.md).

## Try it without a CAC

Use Linux with GNU Make, OpenSSL 3, curl, coreutils and Docker with BuildKit
and a current `docker compose` plugin. The DoD build also needs `unzip`.
Run `make help` to see the available targets and runtime overrides.

```sh
make test
```

This runs real HTTPS requests against a separate Compose project on a random
loopback port. It creates a temporary server identity, test root, intermediate,
clients, CRLs and OCSP responder. It checks missing, foreign, expired,
wrong-purpose and incomplete credentials; a valid chain, headers and SSI;
HTTP/2 when supported by curl; revocation, responder outages and proxy headers.
It removes the fixtures and containers on exit. Initial image builds need
access to Alpine and its packages, but no DoD download, card or existing
credentials. The test CA is never added to the demo image or host trust store.

## Try it with a CAC

By default the server needs DNS and HTTP access to the OCSP responder named
in your authentication certificate. It sends the certificate serial and issuer
identifiers to that responder. An uncached check that cannot establish good
status denies access. See [checking OCSP](examples/ocsp/) for troubleshooting.

```sh
make             # Development server identity, DoD trust bundle, nginx-cac:latest
make run         # docker compose up -d --no-build
docker compose ps
```

Open **<https://localhost:8443/>**. Change the loopback port with e.g.
`HTTPS_PORT=9443 make run`. If your browser doesn't already work with CAC
sites, configure your smartcard reader, middleware (e.g. OpenSC) and appropriate
DoD roots and intermediates in the OS/browser first.

1. The **server** presents a self-signed localhost certificate. Verify its
   fingerprint (`openssl x509 -in certificate.pem -noout -sha256 -fingerprint`)
   before making a temporary local exception. This is independent of client
   authentication. Don't ignore certificate warnings on a real site.
2. Select your **client** authentication certificate and enter the PIN if
   prompted. Browser prompt order and caching vary. Use a fresh browser
   session to change credentials.
3. Expect “You did it!”, the subject and days remaining. The browser's network
   inspector shows `X-Subject-DN` and `X-Client-Verified: SUCCESS`. Treat this
   information as personal data. Without a certificate, expect HTTP 400 rather
   than the demo page.

```sh
make logs        # Follow NGINX logs; Ctrl-C stops following
make stop        # Remove the demo container and network
```

For **isolated testing only**, `make run-offline` still requires a trusted
client certificate but does **not** check revocation. `make run` restores OCSP.
For disconnected sites that require revocation checking, use [CRLs](examples/crl/).

## Build once, supply the server identity at runtime

The [Alpine image](Dockerfile) contains NGINX, the demonstration and **public**
DoD CA certificates. [Compose](compose.yaml) mounts the server chain read-only
and supplies the private key as `/run/secrets/server_key`. Local file-backed
Compose secrets are **not** an encrypted vault. Restrict host file permissions
and access to the Docker daemon. Other runtimes can supply the same files.

* `make cert` creates a localhost development certificate signed with SHA-384
  and a P-384 key if absent. Existing keys are reused regardless of curve.
  It checks expiration but doesn't rotate credentials. To replace a
  development identity, stop the demo and move the old pair somewhere secure
  first. `make clean` removes only the generated DoD trust file.
* `make build` builds the image without generating credentials. To use your
  own identity, supply a PEM chain (leaf first) and matching key readable by
  NGINX at startup. For example:

  ```sh
  make build
  SERVER_CERT=/secure/fullchain.pem SERVER_KEY=/secure/server.key make run
  ```

  Recreate the container after replacing mounted files (`docker compose up
  -d --force-recreate` with the same settings). No image rebuild is needed.
* To ship the image with `docker save` / `docker load`, provide the Compose
  file and provision a separate identity at the destination. **Older images
  from this project contained a private key.** Rebuilding doesn't erase old
  layers, exports or registry copies. Retire any credentials shared that way.

## Updating the trust bundle

`make roots` obtains the [DoD PKI distribution](https://public.cyber.mil/pki-pke/)
when needed. `make update-roots` forces a fresh download. The [Makefile](Makefile)
checks the combined DER PKCS#7 payload against a pinned SHA-256 digest before
converting it to PEM and replacing `DoDRoots.crt`. Despite the filename, the
bundle includes intermediate CAs. Rebuild and recreate after trust changes.

A changed distribution fails closed rather than silently changing whom the
site trusts. The pin identifies the expected bytes, not the publisher. Before
changing `DOD_SHA256`, validate the release against independently trusted DoD
material and review the CA changes. Don't just copy a new hash from a download.
To refresh the floating Alpine base and packages explicitly, use `make roots`
then `docker build --pull --no-cache -t nginx-cac:latest .`.

## Beyond the baseline

Each example is an optional Compose overlay using the same TLS server:

* [Offline test](examples/ocsp/) — disable the default online check for isolated tests.
* [CRLs](examples/crl/) — replace OCSP with local revocation lists for the chain.
* [Reverse proxy](examples/reverse-proxy/) — pass verified identity to an isolated HTTP application.

Before deploying, select approved trust anchors, credential and revocation
policies, authorize users separately and protect the upstream connection.
Replace the localhost identity, review TLS policy and HSTS for the real domain,
remove identity echoes, and protect logs. This demonstration isn't a production
DoD configuration or a compliance claim.
