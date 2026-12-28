-- =============================================================================
-- Encrypts PAYMENTS.CARD_LAST4, PAYMENTS.IBAN and ARTWORK_DOCUMENTS.AUTHENTICITY_CERT.
-- =============================================================================
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
ALTER SESSION SET CONTAINER = ORCLPDB1;

PROMPT === 1. Encrypted copies of the columns ===
ALTER TABLE vault_owner.payments ADD (card_last4_enc RAW(34), iban_enc RAW(64));
ALTER TABLE vault_owner.artwork_documents ADD (authenticity_cert_enc RAW(230));

LOCK TABLE vault_owner.payments, vault_owner.artwork_documents IN EXCLUSIVE MODE;
UPDATE vault_owner.payments
   SET card_last4_enc = vault_crypto.field_crypto.encrypt(card_last4, 'PAYMENTS.CARD_LAST4:' || payment_id),
       iban_enc       = vault_crypto.field_crypto.encrypt(iban, 'PAYMENTS.IBAN:' || payment_id);
UPDATE vault_owner.artwork_documents
   SET authenticity_cert_enc = vault_crypto.field_crypto.encrypt(
         authenticity_cert, 'ARTWORK_DOCUMENTS.AUTHENTICITY_CERT:' || doc_id);

PROMPT === 2. Check: if a value does not decrypt to the original, stop and keep the plaintext ===
DECLARE
  v_bad  PLS_INTEGER;
BEGIN
  SELECT (SELECT COUNT(*) FROM vault_owner.payments
           WHERE vault_crypto.field_crypto.decrypt(card_last4_enc, 'PAYMENTS.CARD_LAST4:' || payment_id) <> card_last4
              OR vault_crypto.field_crypto.decrypt(iban_enc, 'PAYMENTS.IBAN:' || payment_id) <> iban)
       + (SELECT COUNT(*) FROM vault_owner.artwork_documents
           WHERE vault_crypto.field_crypto.decrypt(authenticity_cert_enc,
                   'ARTWORK_DOCUMENTS.AUTHENTICITY_CERT:' || doc_id) <> authenticity_cert)
    INTO v_bad FROM dual;
  IF v_bad > 0 THEN
    RAISE_APPLICATION_ERROR(-20011, v_bad || ' rows do not decrypt correctly');
  END IF;
END;
/

PROMPT === 3. Replace the plaintext columns ===

EXEC DBMS_FGA.DROP_POLICY('VAULT_OWNER', 'PAYMENTS', 'VAULT_FGA_PAYMENTS')
EXEC DBMS_FGA.DROP_POLICY('VAULT_OWNER', 'ARTWORK_DOCUMENTS', 'VAULT_FGA_DOCS')

ALTER TABLE vault_owner.payments MODIFY (card_last4_enc NOT NULL, iban_enc NOT NULL);
ALTER TABLE vault_owner.payments DROP (card_last4, iban);
ALTER TABLE vault_owner.payments RENAME COLUMN card_last4_enc TO card_last4;
ALTER TABLE vault_owner.payments RENAME COLUMN iban_enc TO iban;
ALTER TABLE vault_owner.artwork_documents DROP (authenticity_cert);
ALTER TABLE vault_owner.artwork_documents RENAME COLUMN authenticity_cert_enc TO authenticity_cert;

PROMPT === 4. Views that decrypt, for the analyst ===
CREATE VIEW vault_owner.payments_clear AS
SELECT payment_id, auction_id, user_id, amount,
       CAST(vault_crypto.field_crypto.decrypt(card_last4, 'PAYMENTS.CARD_LAST4:' || payment_id) AS VARCHAR2(4)) AS card_last4,
       CAST(vault_crypto.field_crypto.decrypt(iban, 'PAYMENTS.IBAN:' || payment_id) AS VARCHAR2(34)) AS iban,
       status
  FROM vault_owner.payments;

CREATE VIEW vault_owner.artwork_documents_clear AS
SELECT doc_id, artwork_id, doc_type, provenance_text,
       CAST(vault_crypto.field_crypto.decrypt(authenticity_cert,
              'ARTWORK_DOCUMENTS.AUTHENTICITY_CERT:' || doc_id) AS VARCHAR2(200)) AS authenticity_cert
  FROM vault_owner.artwork_documents;

GRANT SELECT ON vault_owner.payments_clear TO role_vault_analyst;
GRANT SELECT ON vault_owner.artwork_documents_clear TO role_vault_analyst;

CREATE TRIGGER vault_owner.payments_clear_ins
INSTEAD OF INSERT ON vault_owner.payments_clear FOR EACH ROW
DECLARE
  v_id  payments.payment_id%TYPE;
BEGIN
  INSERT INTO payments (auction_id, user_id, amount, card_last4, iban, status)
  VALUES (:NEW.auction_id, :NEW.user_id, :NEW.amount, HEXTORAW('00'), HEXTORAW('00'), NVL(:NEW.status, 'PENDING'))
  RETURNING payment_id INTO v_id;
  UPDATE payments
     SET card_last4 = vault_crypto.field_crypto.encrypt(:NEW.card_last4, 'PAYMENTS.CARD_LAST4:' || v_id),
         iban       = vault_crypto.field_crypto.encrypt(:NEW.iban, 'PAYMENTS.IBAN:' || v_id)
   WHERE payment_id = v_id;
END;
/
SHOW ERRORS

CREATE TRIGGER vault_owner.artwork_documents_clear_ins
INSTEAD OF INSERT ON vault_owner.artwork_documents_clear FOR EACH ROW
DECLARE
  v_id  artwork_documents.doc_id%TYPE;
BEGIN
  INSERT INTO artwork_documents (artwork_id, doc_type, provenance_text)
  VALUES (:NEW.artwork_id, :NEW.doc_type, :NEW.provenance_text)
  RETURNING doc_id INTO v_id;
  UPDATE artwork_documents
     SET authenticity_cert = vault_crypto.field_crypto.encrypt(
           :NEW.authenticity_cert, 'ARTWORK_DOCUMENTS.AUTHENTICITY_CERT:' || v_id)
   WHERE doc_id = v_id;
END;
/
SHOW ERRORS

PROMPT === 5. FGA policies again (this script also ends with EXIT) ===
@/opt/oracle/scripts/setup/04b_fga.sql
