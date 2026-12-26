-- =============================================================================
-- The Vault | 04b_fga.sql
-- Fine-Grained Auditing pe coloanele sensibile. Se ruleaza ca VAULT_OWNER
-- (proprietarul tabelelor), dupa 04_audit_policies.sql.
--
-- Prerequisit (ca SYSDBA in ORCLPDB1):
--   GRANT EXECUTE ON dbms_fga TO vault_owner;
--
--   docker cp scripts/setup/04b_fga.sql oracle-db:/tmp/
--   docker exec -it oracle-db sqlplus vault_owner@//localhost:1521/ORCLPDB1 @/tmp/04b_fga.sql
--
-- Dupa rulare, drepturile pe DBMS_FGA se pot retrage:
--   REVOKE EXECUTE ON dbms_fga FROM vault_owner;
-- =============================================================================

SET ECHO OFF
SET VERIFY OFF
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

PROMPT === The Vault: Fine-Grained Auditing ===

-- Curatare, daca politicile exista deja
BEGIN
  BEGIN DBMS_FGA.DROP_POLICY('VAULT_OWNER', 'PAYMENTS', 'VAULT_FGA_PAYMENTS');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  BEGIN DBMS_FGA.DROP_POLICY('VAULT_OWNER', 'ARTWORK_DOCUMENTS', 'VAULT_FGA_DOCS');
  EXCEPTION WHEN OTHERS THEN NULL; END;
END;
/

BEGIN
  DBMS_FGA.ADD_POLICY(
    object_schema     => 'VAULT_OWNER',
    object_name       => 'PAYMENTS',
    policy_name       => 'VAULT_FGA_PAYMENTS',
    audit_column      => 'CARD_LAST4,IBAN',
    audit_column_opts => DBMS_FGA.ANY_COLUMNS,
    statement_types   => 'SELECT',
    enable            => TRUE);

  DBMS_FGA.ADD_POLICY(
    object_schema     => 'VAULT_OWNER',
    object_name       => 'ARTWORK_DOCUMENTS',
    policy_name       => 'VAULT_FGA_DOCS',
    audit_column      => 'AUTHENTICITY_CERT',
    audit_column_opts => DBMS_FGA.ANY_COLUMNS,
    statement_types   => 'SELECT',
    enable            => TRUE);
END;
/

PROMPT
PROMPT Politici FGA:
COLUMN object_name FORMAT A22
COLUMN policy_name FORMAT A22
COLUMN policy_column FORMAT A20
COLUMN enabled FORMAT A8
SELECT object_name, policy_name, policy_column, enabled
  FROM user_audit_policies
  JOIN user_audit_policy_columns USING (object_name, policy_name)
 ORDER BY object_name, policy_column;

PROMPT
PROMPT OK.

EXIT
