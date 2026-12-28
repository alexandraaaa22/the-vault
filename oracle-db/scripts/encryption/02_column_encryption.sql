-- =============================================================================
-- Keys and functions for column encryption
-- =============================================================================
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET LINESIZE 200
ALTER SESSION SET CONTAINER = ORCLPDB1;

PROMPT === 1. Schema and table of keys ===

CREATE USER vault_crypto NO AUTHENTICATION DEFAULT TABLESPACE users QUOTA 10M ON users;
GRANT EXECUTE ON sys.dbms_crypto TO vault_crypto;
CREATE OR REPLACE DIRECTORY vault_kek_dir AS '/opt/oracle/keystore/kek';
GRANT READ ON DIRECTORY vault_kek_dir TO vault_crypto;

CREATE TABLE vault_crypto.data_keys (
  key_id       NUMBER(5) PRIMARY KEY,
  kek_version  NUMBER(5) NOT NULL,
  wrapped_key  RAW(60) NOT NULL,   -- the DEK, encrypted by the KEK
  status       VARCHAR2(10) NOT NULL CHECK (status IN ('ACTIVE', 'RETIRED')),
  created_at   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);
-- At most one active key
CREATE UNIQUE INDEX vault_crypto.data_keys_active_uk
  ON vault_crypto.data_keys (CASE WHEN status = 'ACTIVE' THEN 1 END);

PROMPT === 2. KEY_STORE: encryption and keys (internal, granted to nobody) ===
CREATE OR REPLACE PACKAGE vault_crypto.key_store AS
  -- Encrypted format: IV (12 bytes) || tag (16) || ciphertext
  FUNCTION  encrypt_raw(p_data RAW, p_key RAW, p_aad VARCHAR2) RETURN RAW;
  FUNCTION  decrypt_raw(p_data RAW, p_key RAW, p_aad VARCHAR2) RETURN RAW;
  FUNCTION  get_key(p_key_id PLS_INTEGER) RETURN RAW;
  PROCEDURE create_key(p_kek_version PLS_INTEGER);   -- new active DEK
  PROCEDURE rewrap_keys(p_kek_version PLS_INTEGER);  -- same DEKs, another KEK
END;
/
CREATE OR REPLACE PACKAGE BODY vault_crypto.key_store AS
  operation_mode CONSTANT PLS_INTEGER :=
    DBMS_CRYPTO.ENCRYPT_AES256 + DBMS_CRYPTO.CHAIN_GCM + DBMS_CRYPTO.PAD_NONE;

  FUNCTION encrypt_raw(p_data RAW, p_key RAW, p_aad VARCHAR2) RETURN RAW IS
    v_iv     RAW(12) := DBMS_CRYPTO.RANDOMBYTES(12);
    v_tag    RAW(16);
    v_crypt  RAW(2000);
  BEGIN
    v_crypt := DBMS_CRYPTO.ENCRYPT(src => p_data, typ => operation_mode, key => p_key, iv => v_iv,
                                   aad => UTL_I18N.STRING_TO_RAW(p_aad, 'AL32UTF8'), tag => v_tag);
    RETURN UTL_RAW.CONCAT(v_iv, v_tag, v_crypt);
  END;

  FUNCTION decrypt_raw(p_data RAW, p_key RAW, p_aad VARCHAR2) RETURN RAW IS
  BEGIN
    RETURN DBMS_CRYPTO.DECRYPT(src => UTL_RAW.SUBSTR(p_data, 29), typ => operation_mode, key => p_key,
                               iv  => UTL_RAW.SUBSTR(p_data, 1, 12),
                               aad => UTL_I18N.STRING_TO_RAW(p_aad, 'AL32UTF8'),
                               tag => UTL_RAW.SUBSTR(p_data, 13, 16));
  END;

  FUNCTION read_kek(p_version PLS_INTEGER) RETURN RAW IS
    v_file  BFILE := BFILENAME('VAULT_KEK_DIR', 'kek_v' || p_version || '.bin');
    v_kek   RAW(32);
  BEGIN
    DBMS_LOB.FILEOPEN(v_file);
    v_kek := DBMS_LOB.SUBSTR(v_file, 32, 1);
    DBMS_LOB.FILECLOSE(v_file);
    RETURN v_kek;
  END;

  FUNCTION get_key(p_key_id PLS_INTEGER) RETURN RAW IS
    v_row  data_keys%ROWTYPE;
  BEGIN
    SELECT * INTO v_row FROM data_keys WHERE key_id = p_key_id;
    RETURN decrypt_raw(v_row.wrapped_key, read_kek(v_row.kek_version), 'DATA_KEYS:' || p_key_id);
  END;

  PROCEDURE create_key(p_kek_version PLS_INTEGER) IS
    v_id       PLS_INTEGER;
    v_wrapped  data_keys.wrapped_key%TYPE;
  BEGIN
    SELECT NVL(MAX(key_id), 0) + 1 INTO v_id FROM data_keys;
    v_wrapped := encrypt_raw(DBMS_CRYPTO.RANDOMBYTES(32), read_kek(p_kek_version), 'DATA_KEYS:' || v_id);
    UPDATE data_keys SET status = 'RETIRED' WHERE status = 'ACTIVE';
    INSERT INTO data_keys (key_id, kek_version, wrapped_key, status)
    VALUES (v_id, p_kek_version, v_wrapped, 'ACTIVE');
  END;

  PROCEDURE rewrap_keys(p_kek_version PLS_INTEGER) IS
    v_wrapped  data_keys.wrapped_key%TYPE;
  BEGIN
    FOR k IN (SELECT key_id FROM data_keys FOR UPDATE) LOOP
      v_wrapped := encrypt_raw(get_key(k.key_id), read_kek(p_kek_version), 'DATA_KEYS:' || k.key_id);
      UPDATE data_keys SET wrapped_key = v_wrapped, kek_version = p_kek_version WHERE key_id = k.key_id;
    END LOOP;
  END;
END;
/
SHOW ERRORS

PROMPT === 3. FIELD_CRYPTO: encrypts the values ===
CREATE OR REPLACE PACKAGE vault_crypto.field_crypto AS
  -- p_context is the AAD. Encrypted format: key_id (2 bytes) || output of encrypt_raw
  FUNCTION encrypt(p_text VARCHAR2, p_context VARCHAR2) RETURN RAW;
  FUNCTION decrypt(p_data RAW, p_context VARCHAR2) RETURN VARCHAR2;
END;
/
CREATE OR REPLACE PACKAGE BODY vault_crypto.field_crypto AS
  FUNCTION encrypt(p_text VARCHAR2, p_context VARCHAR2) RETURN RAW IS
    v_id  PLS_INTEGER;
  BEGIN
    IF p_text IS NULL THEN RETURN NULL; END IF;
    SELECT key_id INTO v_id FROM data_keys WHERE status = 'ACTIVE';
    RETURN UTL_RAW.CONCAT(HEXTORAW(TO_CHAR(v_id, 'FM0XXX')),
      key_store.encrypt_raw(UTL_I18N.STRING_TO_RAW(p_text, 'AL32UTF8'), key_store.get_key(v_id), p_context));
  END;

  FUNCTION decrypt(p_data RAW, p_context VARCHAR2) RETURN VARCHAR2 IS
    v_id  PLS_INTEGER;
  BEGIN
    IF p_data IS NULL THEN RETURN NULL; END IF;
    v_id := TO_NUMBER(RAWTOHEX(UTL_RAW.SUBSTR(p_data, 1, 2)), 'XXXX');
    RETURN UTL_I18N.RAW_TO_CHAR(
      key_store.decrypt_raw(UTL_RAW.SUBSTR(p_data, 3), key_store.get_key(v_id), p_context), 'AL32UTF8');
  END;
END;
/
SHOW ERRORS

GRANT EXECUTE ON vault_crypto.field_crypto TO vault_owner WITH GRANT OPTION;

PROMPT === 4. The first data key ===
EXEC vault_crypto.key_store.create_key(1)
COMMIT;

EXIT
