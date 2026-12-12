# Disposable OCSP responder, not part of the NGINX image.
FROM alpine:latest
RUN apk add --no-cache openssl
WORKDIR /pki
ENTRYPOINT ["openssl", "ocsp", "-port", "8888", "-index", "index.txt", "-CA", "issuer.pem", "-rsigner", "issuer.pem", "-rkey", "issuer.key", "-nmin", "5"]
