.PHONY: all build run stop logs cert clean

all: cert build

build: DoDRoots.crt
	docker build -t nginx-cac:latest .

run:
	docker compose up -d --no-build

stop:
	docker compose down

logs:
	docker compose logs -f

# Local development only. Never replace an existing identity based on mtime.
cert: certificate.pem
	@openssl x509 -in $< -noout -checkend 0 || { \
	    echo 'Replace the expired/invalid certificate before starting NGINX.' >&2; exit 1; }

certificate.pem: | key.pem
	openssl req -new -x509 -sha256 -days 365 -key key.pem -out $@ \
	    -subj /CN=localhost -addext 'basicConstraints=critical,CA:FALSE' \
	    -addext 'extendedKeyUsage=serverAuth' \
	    -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1,IP:::1'

key.pem:
	@test ! -e certificate.pem || { echo 'Missing key for certificate.pem' >&2; exit 1; }
	umask 077; openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:prime256v1 -out $@

clean:
	rm -f DoDRoots.crt

# See https://public.cyber.mil/pki-pke/pkipke-document-library/?_dl_facet_pkipke_type=popular-dod-certs
# for instructions on how to obtain DoD PKI certs -- which are *not*
# CAC-firewalled. The ZIP file they link you to includes the raw DoD Root certs
# in various formats.

# File name format *inside* the ZIP file
ROOT_CERTS := Certificates_PKCS7_v5_14_DoD

# Format of the ZIP file name itself
ROOT_CERTS_FILE_NAME := unclass-certificates_pkcs7_DoD
#ROOT_CERTS_FILE_NAME := $(shell echo $(ROOT_CERTS) | tr A-Z. a-z- )

# Current versions of the DoD PKI distro contain all the certs in a pkcs7 bundle,
# which NGINX doesn't handle natively, but is not too difficult to have openssl
# convert into a bunch of concatenated individual PEM-format certs.
# unzip -p is used to dump directly to stdout
DoDRoots.crt: $(ROOT_CERTS_FILE_NAME).zip
	unzip -p "$<" '$(ROOT_CERTS)/$(ROOT_CERTS).der.p7b' | openssl pkcs7 -inform der -out "$@" -print_certs

# As of 2019-06-27 this worked
# As of 2022-04-25 this still works
# As of 2024-05-27 this needed updates to match latest DoD certs version and
#                  change in layout from PEM-encoded to DER-encoded certs
$(ROOT_CERTS_FILE_NAME).zip:
	curl -s -o "$@" "https://dl.dod.cyber.mil/wp-content/uploads/pki-pke/zip/$@"
