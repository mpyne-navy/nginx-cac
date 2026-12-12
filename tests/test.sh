#!/bin/sh
set -eu
umask 077
export COMPOSE_PROJECT_NAME=nginx-cac-test-$$ HTTPS_PORT=0 TEST_TRUST=root.pem
TEST_DIR=$(mktemp -d)
export TEST_DIR SERVER_CERT=$TEST_DIR/certificate.pem SERVER_KEY=$TEST_DIR/key.pem
export BACKEND_IMAGE=$COMPOSE_PROJECT_NAME-server
proxy=examples/reverse-proxy/compose.yaml

compose() {
    docker compose --progress quiet -f compose.yaml -f tests/compose.yaml "$@"
}
cleanup() {
    if [ "$?" != 0 ]; then compose --profile ocsp -f "$proxy" logs >&2 || true; fi
    compose --profile ocsp -f "$proxy" down --rmi local || true
    docker image rm "$BACKEND_IMAGE" >/dev/null 2>&1 || true
    rm -rf "$TEST_DIR"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP

make -C "$TEST_DIR" -f "$PWD/Makefile" cert
script=$PWD/tests/pki.sh
if ! (cd "$TEST_DIR" && sh "$script") > "$TEST_DIR/pki.log" 2>&1; then
    cat "$TEST_DIR/pki.log" >&2
    exit 1
fi
start() {
    compose "$@" up --wait --wait-timeout 30 --build --pull never
    address=$(compose port nginx 443)
    url=https://$address/
}

check() {
    expected=$1 label=$2
    shift 2
    status=$(curl -q -sS --noproxy '*' --max-time 10 --retry 3 --retry-connrefused \
        --cacert "$SERVER_CERT" -D "$TEST_DIR/headers" -o "$TEST_DIR/body" \
        -w '%{http_code}' "$@" "$url")
    if [ "$status" != "$expected" ]; then
        echo "$label: expected $expected, got $status" >&2
        exit 1
    fi
    echo "OK: $label ($status)"
}
client() {
    check "$1" "$2" --cert "$TEST_DIR/$2.chain" --key "$TEST_DIR/$2.key"
}

echo 'Checking mTLS with the offline test overlay (no revocation checks)'
start -f examples/ocsp/compose.offline.yaml
check 400 'no certificate'
grep -q 'No required SSL certificate' "$TEST_DIR/body"
client 400 foreign
grep -q 'SSL certificate error' "$TEST_DIR/body"
client 400 expired
grep -q 'SSL certificate error' "$TEST_DIR/body"
client 400 wrong-purpose
grep -q 'SSL certificate error' "$TEST_DIR/body"
check 400 'missing intermediate' --cert "$TEST_DIR/valid.pem" --key "$TEST_DIR/valid.key"
client 200 valid
grep -qi '^x-client-verified: SUCCESS' "$TEST_DIR/headers"
grep -qi '^x-subject-dn: CN=valid' "$TEST_DIR/headers"
grep -q '<b>CN=valid</b>' "$TEST_DIR/body"
echo 'OK: authenticated identity in headers and SSI'
if curl -V | grep -qw HTTP2; then
    grep -q '^HTTP/2 200' "$TEST_DIR/headers"
    echo 'OK: negotiated HTTP/2'
fi

# Controls: without revocation checks these credentials are accepted.
client 200 revoked
client 200 no-aia
# Mirror the DoD file: NGINX can now supply a missing intermediate itself.
TEST_TRUST=bundle.pem
export CLIENT_CRLS=$TEST_DIR/crls.pem
echo 'Checking CRLs'
start -f examples/crl/compose.yaml
client 200 valid
client 400 revoked

echo 'Checking default leaf OCSP with the local responder'
start --profile ocsp
check 200 'valid leaf, server has intermediate' --cert "$TEST_DIR/valid.pem" --key "$TEST_DIR/valid.key"
client 400 revoked
client 400 no-aia
# Use a fresh serial to avoid hitting the OCSP cache during the outage.
compose --profile ocsp stop responder
echo 'Responder offline: cached good vs. previously unseen certificate'
client 200 valid
client 400 unavailable

echo 'Checking reverse proxy with default OCSP'
start --profile ocsp -f "$proxy"
url=${url}app/
check 400 'no certificate at /app/'
client 400 revoked
check 200 'authenticated upstream request' --cert "$TEST_DIR/valid.chain" --key "$TEST_DIR/valid.key" \
    -H 'X-Client-Verified: spoof' -H 'X-Client-DN: spoof' -H 'X-Client-Issuer: spoof' -H 'X-Client-Serial: spoof'
grep -qx 'Verified: SUCCESS' "$TEST_DIR/body"
grep -qx 'Subject: CN=valid' "$TEST_DIR/body"
grep -qx 'Issuer: CN=issuer' "$TEST_DIR/body"
grep -qx 'Serial: 1000' "$TEST_DIR/body"
echo 'OK: upstream identity comes from TLS, not request headers'
