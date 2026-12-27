-- =============================================================================
-- The Vault | encryption/01_tde.sql
-- Transparent Data Encryption, following Lab 2 (exercises 1-3): keystore, master
-- keys and online encryption of the USERS tablespace. Run as SYSDBA, in CDB$ROOT.
--
-- Called by enable_encryption.sh, after WALLET_ROOT was set and the database was
-- restarted. Runs only once.
-- If it stops halfway, continue by hand from the step that failed.
--
-- TDE comes before column encryption, so that plaintext left over in old blocks
-- is encrypted on disk too.
-- =============================================================================

SET ECHO OFF
SET VERIFY OFF
SET LINESIZE 200
SET PAGESIZE 100
COLUMN wrl_parameter FORMAT A30
COLUMN status FORMAT A20
COLUMN tag FORMAT A20
COLUMN name FORMAT A12
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

-- Defines pw_keystore
@/opt/oracle/scripts/setup/passwords.sql

ALTER SESSION SET CONTAINER = CDB$ROOT;

PROMPT === 1. Keystore ===
SHOW PARAMETER wallet_root
ALTER SYSTEM SET TDE_CONFIGURATION = "KEYSTORE_CONFIGURATION=FILE" SCOPE = BOTH;
-- SELECT con_id, wrl_parameter, status, wallet_type, keystore_mode FROM v$encryption_wallet;

ADMINISTER KEY MANAGEMENT CREATE KEYSTORE IDENTIFIED BY "&pw_keystore";
ADMINISTER KEY MANAGEMENT SET KEYSTORE OPEN IDENTIFIED BY "&pw_keystore" CONTAINER = ALL;

PROMPT === 2. Master keys (CDB and PDB) ===
ADMINISTER KEY MANAGEMENT SET KEY USING TAG 'vault_initial'
  IDENTIFIED BY "&pw_keystore" WITH BACKUP CONTAINER = ALL;
SELECT con_id, tag, activation_time FROM v$encryption_keys ORDER BY activation_time;

-- 3. Auto-login: disabled on purpose. After every restart the keystore must be
-- opened by hand, as SYSDBA in CDB$ROOT; until then USERS gives ORA-28365:
--   ADMINISTER KEY MANAGEMENT SET KEYSTORE OPEN IDENTIFIED BY "<password>" CONTAINER = ALL;
--
-- PROMPT === 3. Auto-login ===
-- ADMINISTER KEY MANAGEMENT CREATE LOCAL AUTO_LOGIN KEYSTORE
--   FROM KEYSTORE IDENTIFIED BY "&pw_keystore";
-- ADMINISTER KEY MANAGEMENT SET KEYSTORE CLOSE IDENTIFIED BY "&pw_keystore" CONTAINER = ALL;
SELECT con_id, status, wallet_type, keystore_mode FROM v$encryption_wallet;

PROMPT === 4. Encrypting the USERS tablespace ===
ALTER SESSION SET CONTAINER = ORCLPDB1;
-- Commented lines: checks only (IBANs readable in the datafile before and after).
-- SELECT status, wallet_type FROM v$encryption_wallet;

-- COLUMN file_name NEW_VALUE users_file FORMAT A120
-- ALTER SYSTEM CHECKPOINT;
-- SELECT file_name FROM dba_data_files WHERE tablespace_name = 'USERS';
-- PROMPT Lines with an IBAN in the datafile, before:
-- HOST strings "&users_file" | grep -c RO49VALT

-- Online: the tables stay available
ALTER TABLESPACE users ENCRYPTION ONLINE USING 'AES256' ENCRYPT;

-- ALTER SYSTEM CHECKPOINT;
-- SELECT file_name FROM dba_data_files WHERE tablespace_name = 'USERS';
-- PROMPT Lines with an IBAN in the datafile, after (expected: 0):
-- HOST strings "&users_file" | grep -c RO49VALT

-- SELECT t.name, e.encryptionalg, e.status
--   FROM v$encrypted_tablespaces e
--   JOIN v$tablespace t ON t.ts# = e.ts# AND t.con_id = e.con_id;

EXIT
