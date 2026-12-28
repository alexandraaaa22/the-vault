#!/bin/bash
# =============================================================================
# The Vault | encryption/rotate_kek.sh
# Rotates the KEK: generates kek_v<N+1>.bin and wraps the data keys again.
# The data is not re-encrypted. The old file is kept, for old backups;
# delete it once no backup depends on it.
# =============================================================================
set -euo pipefail

docker exec -i oracle-db bash -s <<'IN'
set -euo pipefail
umask 077
cd /opt/oracle/keystore/kek
last=$(ls kek_v*.bin | sed 's/[^0-9]//g' | sort -n | tail -1)
next=$((last + 1))
openssl rand -out "kek_v$next.bin" 32
sqlplus -s -L / as sysdba <<SQL
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
ALTER SESSION SET CONTAINER = ORCLPDB1;
EXEC vault_crypto.key_store.rewrap_keys($next)
COMMIT;
SELECT key_id, kek_version, status FROM vault_crypto.data_keys ORDER BY key_id;
EXIT
SQL
echo "Active KEK: v$next"
IN
