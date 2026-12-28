-- =============================================================================
-- The Vault | encryption/04_rotate_keys.sql
-- Rotates the data key (DEK) and re-encrypts the columns.
-- =============================================================================

SET ECHO OFF
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

ALTER SESSION SET CONTAINER = ORCLPDB1;
SET SERVEROUTPUT ON

DECLARE
  v_kek  PLS_INTEGER;
BEGIN
  LOCK TABLE vault_owner.payments, vault_owner.artwork_documents IN EXCLUSIVE MODE;

  SELECT kek_version INTO v_kek FROM vault_crypto.data_keys WHERE status = 'ACTIVE';
  vault_crypto.key_store.create_key(v_kek);

  UPDATE vault_owner.payments
     SET card_last4 = vault_crypto.field_crypto.encrypt(
           vault_crypto.field_crypto.decrypt(card_last4, 'PAYMENTS.CARD_LAST4:' || payment_id),
           'PAYMENTS.CARD_LAST4:' || payment_id),
         iban = vault_crypto.field_crypto.encrypt(
           vault_crypto.field_crypto.decrypt(iban, 'PAYMENTS.IBAN:' || payment_id),
           'PAYMENTS.IBAN:' || payment_id);
  DBMS_OUTPUT.PUT_LINE('PAYMENTS: ' || SQL%ROWCOUNT || ' rows re-encrypted');

  UPDATE vault_owner.artwork_documents
     SET authenticity_cert = vault_crypto.field_crypto.encrypt(
           vault_crypto.field_crypto.decrypt(authenticity_cert,
             'ARTWORK_DOCUMENTS.AUTHENTICITY_CERT:' || doc_id),
           'ARTWORK_DOCUMENTS.AUTHENTICITY_CERT:' || doc_id);
  DBMS_OUTPUT.PUT_LINE('ARTWORK_DOCUMENTS: ' || SQL%ROWCOUNT || ' rows re-encrypted');

  COMMIT;
END;
/

SELECT key_id, kek_version, status, created_at FROM vault_crypto.data_keys ORDER BY key_id;

EXIT
