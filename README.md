# Introduction

This is a small configuration demonstrating how to setup client certificate
authentication with NGINX web server and the DoD public-key infrastructure
(PKI). In other words, this shows how to stand up web sites that enforce login
with a DoD Common Access Card (CAC).

This example uses a stock NGINX as the TLS termination point for a site
accessed with a Common Access Card (CAC). No special NGINX module, application
framework or dedicated appliance is required.

Aside from NGINX, this example uses [Docker](https://www.docker.com/),
[Docker Compose](https://docs.docker.com/compose/install/linux/), and
standard Linux development tools like `make`.

## Key Parts

The core of the NGINX configuration in [default.conf](default.conf) is three
directives:

```nginx
ssl_verify_client on;
ssl_verify_depth 4;
ssl_client_certificate /etc/nginx/DoDRoots.crt;
```

This causes NGINX to require a client certificate from the user’s browser,
and verifies its chain against the DoD trust bundle of intermediate and root
certificates. Additionally, it checks if the client certificate
[has been revoked using OCSP](ocsp.conf) by default.

The sample uses TLS 1.2/1.3, HTTP/2 and server-side includes (SSI). Aside from
getting CAC working, it doesn’t enforce any specific card profile requirements
and doesn’t hook into any authentication/authorization systems. See [client
policy](docs/client-policy.md) for more detail on what is or is not done.

## Try it without a CAC

Use Linux with GNU Make, OpenSSL 3, curl, coreutils and Docker with BuildKit
and a current `docker compose` plugin. The DoD trust store build also needs
`unzip` to process the DoD-packaged root and intermediate CA certificates.
Run `make help` to see the available targets and runtime overrides. Otherwise,
run:

```sh
make test
```

This runs real HTTPS requests against a separate Docker Compose project on a
random loopback port (so it never leaves the local system).

The Compose project creates various test PKI certificates, including temporary
server identity, test root, intermediate, clients, CRLs and OCSP responder
certs. It then checks missing, foreign, expired, wrong-purpose and incomplete
credentials against the server.

HTTP/2 is checked when supported by curl. It also validates OCSP (revocation,
responder outages) and reverse proxy types of usages, which are included as
example add-ons configs.

After the test is over, containers and test certs are removed on exit. The
initial image build needs access to Alpine and its packages, but works without
the DoD certificates or existing credentials (including CAC or JITC test
certs). The test CA is never added to the demo image or host trust store.

## Try it with a CAC

This is the more interesting part. Before you begin, you should ensure that the
DoD root certs are already loaded and configured on your OS, along with any
smart card middlewares you may need (e.g. OpenSC or p11-kit). If you can’t
reach any existing CAC-protected websites then this should not work either.

In addition, by default the server will need DNS and HTTP access to the OCSP
responder named in your authentication certificate (DoD CAC certificates will
specify such an OCSP server). NGINX will then send certificate serial and
issuer identifiers to that responder. An uncached check that cannot establish
certificate validity denies access. See [checking OCSP](examples/ocsp/) for
troubleshooting.

Run:

```sh
make             # Development server identity, DoD trust bundle, nginx-cac:latest
make run         # docker compose up -d --no-build
docker compose ps
```

Open **<https://localhost:8443/>**. (You can adjust the port used with e.g.
`HTTPS_PORT=9443 make run`). If your browser doesn't already work with CAC
sites, configure your smartcard reader, middleware (e.g. OpenSC) and
appropriate DoD roots and intermediates in the OS/browser first.

1. The **server** presents a self-signed localhost certificate, which will flag
   in browsers as a security risk because it cannot tell if the certificate is
   trusted or untrusted. Verify its fingerprint (`openssl x509 -in
   certificate.pem -noout -sha256 -fingerprint`) before making a temporary
   local exception. Don't ignore certificate warnings on a real site!
2. Select your **client** authentication certificate and enter the PIN if
   prompted. Browser prompt order and caching vary. If you have restarted the
   server you may need to use a fresh browser session to change credentials, or
   even simply removing the CAC and re-inserting it between page reloads.
3. Expect to see “You did it!”, along with the CAC's subject name (name +
   DODID) and days remaining. The browser's network inspector shows
   `X-Subject-DN` and `X-Client-Verified: SUCCESS`. Note this information is
   already PII (albeit non-sensitive), so treat this information as you would
   personal data.

```sh
make logs        # Follow NGINX logs; Ctrl-C stops following
make stop        # Remove the demo container and network
```

### Avoiding network calls to DoD OCSP server

For **isolated testing only**, `make run-offline` still requires a trusted
client certificate but does **not** check revocation. `make run` restores OCSP.
For disconnected sites that require revocation checking, use [CRLs](examples/crl/).

## Components and Maintenance

### Base Docker image

The Docker image itself is almost literally just `apk add nginx` on an Alpine
Linux `latest` image. `latest` is chosen on purpose but note that this means
that future evolutions of Alpine / NGINX may require changes to adapt to new
deprecations.

### Server identity

The NGINX web server powers everything. It is installed into a Docker
[container image based on Alpine Linux](Dockerfile) using the official Alpine
NGINX package. This image contains NGINX, the working configuration and
**public** DoD CA certificates. [Docker Compose](compose.yaml) mounts the
server-trusted certificate chain read-only and supplies the server’s own
(non-DoD) certificate private key as a [Compose
Secret](https://docs.docker.com/compose/how-tos/use-secrets/).

NOTE: Local file-backed Compose secrets are **not** an encrypted vault.
Restrict host file permissions and access to the Docker daemon. In any kind
of real production deployment you’d want to tie this to your approved secrets
management runtime.

* `make cert` creates a localhost development certificate if absent. It will be
  signed with SHA-384 and use a P-384 key. Existing keys are reused regardless.
  Although it checks certificate expiration, it doesn't rotate credentials. To
  replace a development identity, stop the demo and move the old
  certificate/private-key pair somewhere secure first.
* `make clean` removes the generated DoD trust file only, not the development
  certificate.
* `make build` builds the image without generating credentials. To use your
  own identity, supply a PEM certificate chain (leaf first, then
  intermediate(s)) and matching key readable by NGINX at startup. For example:

  ```sh
  make build
  SERVER_CERT=/secure/fullchain.pem SERVER_KEY=/secure/server.key make run
  ```

  If you change the files, make sure to recreate the container after replacing
  mounted files (`docker compose up -d --force-recreate` with the same
  settings). No image rebuild is needed.


### Container Portability

Previous versions of this repository’s Docker container image have been tested
to work on Linux and Windows (Docker Desktop). Subsequently macOS has worked as
well (with OrbStack).

To ship the image with `docker save` / `docker load`, copy the Compose file to
the destination and also provision a separate identity at the destination by
running `make cert` at the destination. The same Docker container image will be
able to use both identities with the same Compose config.

### Updating the trust bundle

`make roots` obtains the [DoD PKI distribution](https://public.cyber.mil/pki-pke/)
when needed. `make update-roots` forces a fresh download. The Makefile
checks the combined DER PKCS#7 payload against a pinned SHA-256 digest before
converting it to PEM and replacing `DoDRoots.crt`. Despite the filename, the
bundle includes intermediate CAs. Rebuild and recreate after trust changes.

The DoD PKI maintainers occasionally release updates to the distributed PKI.
Changed distributions will fail to apply by default, if changed in the future
make sure to validate the new release before changing the expected `DOD_SHA256`
checksum.

To refresh the floating Alpine base and packages explicitly, use `make roots`,
then `docker build --pull --no-cache -t nginx-cac:latest .`.

## Beyond the baseline

This repo includes a few examples of how to build on the CAC-enforcement
config.  Each example is an optional Compose overlay using the same TLS server:

* [Offline test](examples/ocsp/) - disable the default online check for isolated tests.
* [CRLs](examples/crl/) - replace OCSP with local revocation lists for the chain.
* [Reverse proxy](examples/reverse-proxy/) - pass verified identity to an isolated HTTP application.

## Disclaimer

While this is a significant stepping stone towards working CAC-enabled web
server, it is **not a production configuration** and does not meet DoD SRG /
STIG requirements for production ATO.

To build on this towards a deployment, some items to consider include:

* selecting approved trust anchors (e.g. DoD + commercial, DoD-only, etc.)
* credential and revocation policies (e.g. what to use as canonical user subject name, how to check revocation, etc.)
* authorization of authenticated users (just because you know *who* logged in doesn't say *what* they can do)
* if using a reverse proxy, how connections to the upstream are protected, and how critical headers for the application are made tamper-proof
