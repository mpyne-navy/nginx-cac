# Check client certificates against local CRLs

This overlay replaces online OCSP with local CRLs. From the repository
root, after `make`:

```sh
export CLIENT_CRLS=/absolute/path/to/current-crls.pem
docker compose -f compose.yaml -f examples/crl/compose.yaml up -d
# Visit https://localhost:8443/ or inspect docker compose logs
docker compose -f compose.yaml -f examples/crl/compose.yaml down
```

Supply current, signed CRLs in a single PEM file. Include the CRLs needed to
check the entire client chain (including the intermediate CAs). Missing or
expired CRLs can prevent otherwise valid clients from connecting. NGINX does
not download or refresh them. Plan retrieval, signature/freshness checks and
replacement before `nextUpdate`; rerun `up -d --force-recreate` with the same
files after replacement so NGINX reads the new file. This example does not
supply or automate maintenance of DoD CRLs.

`make test` uses this overlay with two local CRLs and verifies that the same
revoked certificate accepted by the offline test mode is denied with CRLs.
