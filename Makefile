.PHONY: all help test build run run-offline stop logs cert clean roots update-roots

all: cert build

help:
	@printf '%s\n' \
	    'Usage: make [target]' \
	    '' \
	    '  all           Prepare local credentials and build nginx-cac:latest (default)' \
	    '  test          Exercise mTLS, OCSP, CRLs and the proxy without a CAC' \
	    '  run           Start the built image with leaf OCSP at https://localhost:8443/' \
	    '  run-offline   Test without revocation checks (still requires a trusted client)' \
	    '  logs          Follow NGINX logs' \
	    '  stop          Stop and remove the demo' \
	    '' \
	    '  cert          Prepare the localhost development certificate and key' \
	    '  roots         Prepare the pinned DoD CA bundle if needed' \
	    '  update-roots  Force a fresh download and verify the pin' \
	    '  build         Build the image without generating server credentials' \
	    '  clean         Remove DoDRoots.crt, preserving server credentials' \
	    '  help          Show this help' \
	    '' \
	    'Runtime overrides: HTTPS_PORT, SERVER_CERT, SERVER_KEY (see README.md)'

test:
	sh tests/test.sh

build: DoDRoots.crt
	docker build -t nginx-cac:latest .

run:
	docker compose up -d --no-build

run-offline:
	@echo 'WARNING: isolated testing only; client revocation checks are disabled.'
	docker compose -f compose.yaml -f examples/ocsp/compose.offline.yaml up -d --no-build

stop:
	docker compose down

logs:
	docker compose logs -f

# Local development only. Never replace an existing identity based on mtime.
cert: certificate.pem
	@openssl x509 -in $< -noout -checkend 0 || { \
	    echo 'Replace the expired/invalid certificate before starting NGINX.' >&2; exit 1; }

certificate.pem: | key.pem
	openssl req -new -x509 -sha384 -days 365 -key key.pem -out $@ \
	    -subj /CN=localhost -addext 'basicConstraints=critical,CA:FALSE' \
	    -addext 'extendedKeyUsage=serverAuth' \
	    -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1,IP:::1'

key.pem:
	@test ! -e certificate.pem || { echo 'Missing key for certificate.pem' >&2; exit 1; }
	umask 077; set -C; openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:secp384r1 > $@

clean:
	rm -f DoDRoots.crt

roots: DoDRoots.crt

update-roots:
	$(MAKE) -B roots

# Pin the combined DER bundle (v5.14), not the ZIP's metadata or filenames.
# Review changes to the trust set before updating this digest.
DOD_URL := https://dl.dod.cyber.mil/wp-content/uploads/pki-pke/zip/unclass-certificates_pkcs7_DoD.zip
DOD_SHA256 := 7257ea051ac0c5c9b66eafc0e36cf959e68f4cfa4ba7d867b01c5dea1c22b963

# Stage beside the destination so even a failed refresh preserves the old file.
DoDRoots.crt: Makefile
	@set -eu; dir=$$(mktemp -d .roots.XXXXXXXX); \
	trap 'rm -rf "$$dir"' EXIT; \
	curl -fsSL --proto '=https' -o "$$dir/dod.zip" '$(DOD_URL)'; \
	unzip -p "$$dir/dod.zip" '*/Certificates_PKCS7_v*_DoD.der.p7b' > "$$dir/dod.der"; \
	echo "$(DOD_SHA256)  $$dir/dod.der" | sha256sum -c -; \
	openssl pkcs7 -inform DER -in "$$dir/dod.der" -print_certs -out "$$dir/roots.crt"; \
	mv "$$dir/roots.crt" $@
