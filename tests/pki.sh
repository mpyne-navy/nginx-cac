#!/bin/sh
# Run only inside the temporary directory created by test.sh.
set -eu
umask 077

request() {
    openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes \
        -subj "/CN=$1" -keyout "$1.key" -out "$1.csr"
}

# The intermediate issues client certificates. OpenSSL's CA database also
# lets us issue a deliberately expired certificate and track revocations.
cat > ca.conf <<'EOF'
[ca]
default_ca = issuer
[issuer]
certificate = issuer.pem
private_key = issuer.key
database = index.txt
serial = serial
new_certs_dir = .
default_md = sha256
default_days = 2
policy = names
[names]
commonName = supplied
[intermediate]
basicConstraints = critical,CA:TRUE,pathlen:0
keyUsage = critical,keyCertSign,cRLSign
[client]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = clientAuth
authorityInfoAccess = OCSP;URI:http://responder:8888
[no_aia]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = clientAuth
[server_only]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = serverAuth
[ocsp_signer]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,OCSPSigning
EOF

for ca in root unrelated; do
    openssl req -new -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes \
        -subj "/CN=$ca" -days 3 -keyout "$ca.key" -out "$ca.pem" \
        -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign,cRLSign'
done
request issuer
openssl x509 -req -in issuer.csr -CA root.pem -CAkey root.key -set_serial 1 \
    -days 2 -extfile ca.conf -extensions intermediate -out issuer.pem
cat root.pem issuer.pem > bundle.pem

: > index.txt
echo 1000 > serial
# Root has no revocations. Generate its CRL while the database is empty.
openssl ca -config ca.conf -gencrl -crldays 1 -cert root.pem -keyfile root.key -out root.crl
issue() {
    name=$1 profile=$2
    shift 2
    request "$name"
    openssl ca -batch -notext -config ca.conf -extensions "$profile" \
        -in "$name.csr" -out "$name.pem" "$@"
    cat "$name.pem" issuer.pem > "$name.chain"
}
issue valid client
issue expired client -startdate 20000101000000Z -enddate 20000102000000Z
issue wrong-purpose server_only
issue no-aia no_aia
issue unavailable client
issue revoked client
issue responder ocsp_signer
openssl ca -config ca.conf -revoke revoked.pem
openssl ca -config ca.conf -gencrl -crldays 1 -out issuer.crl
cat root.crl issuer.crl > crls.pem

request foreign
openssl x509 -req -in foreign.csr -CA unrelated.pem -CAkey unrelated.key -set_serial 2 \
    -days 1 -extfile ca.conf -extensions client -out foreign.chain
