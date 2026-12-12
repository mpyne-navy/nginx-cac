# Disposable OCSP responder, not part of the NGINX image.
FROM alpine:latest
RUN apk add --no-cache openssl
WORKDIR /pki
ENTRYPOINT ["openssl", "ocsp", "-port", "8888", "-index", "index.txt", "-CA", "issuer.pem", "-rsigner", "responder.pem", "-rkey", "responder.key", "-nmin", "5"]
