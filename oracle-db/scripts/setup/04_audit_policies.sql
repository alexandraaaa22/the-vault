-- =============================================================================
-- The Vault | 04_audit_policies.sql
-- Unified Auditing + Fine-Grained Auditing. Se ruleaza ca VAULT_SEC.
--
--   docker cp scripts/setup/04_audit_policies.sql oracle-db:/tmp/
--   docker exec -it oracle-db sqlplus vault_sec@//localhost:1521/ORCLPDB1 @/tmp/04_audit_policies.sql
--
-- Prerequisit (o data, ca SYSDBA in ORCLPDB1), pentru DBMS_FGA:
--   GRANT EXECUTE ON dbms_fga TO vault_sec;
--
-- Se poate rula de mai multe ori: sterge intai politicile VAULT_* existente.
-- =============================================================================

SET ECHO OFF
SET VERIFY OFF
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

PROMPT === The Vault: politici de audit ===

-- -----------------------------------------------------------------------------
-- 0. Curatare (daca exista politici dintr-o rulare anterioara)
-- -----------------------------------------------------------------------------
BEGIN
  FOR p IN (SELECT DISTINCT policy_name FROM audit_unified_policies
             WHERE policy_name LIKE 'VAULT\_%' ESCAPE '\') LOOP
    BEGIN EXECUTE IMMEDIATE 'NOAUDIT POLICY ' || p.policy_name;
    EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN EXECUTE IMMEDIATE 'NOAUDIT POLICY ' || p.policy_name
                         || ' BY vault_app, vault_analyst';
    EXCEPTION WHEN OTHERS THEN NULL; END;
    EXECUTE IMMEDIATE 'DROP AUDIT POLICY ' || p.policy_name;
  END LOOP;

  BEGIN DBMS_FGA.DROP_POLICY('VAULT_OWNER', 'PAYMENTS', 'VAULT_FGA_PAYMENTS');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  BEGIN DBMS_FGA.DROP_POLICY('VAULT_OWNER', 'ARTWORK_DOCUMENTS', 'VAULT_FGA_DOCS');
  EXCEPTION WHEN OTHERS THEN NULL; END;
END;
/

-- -----------------------------------------------------------------------------
-- 1. Autentificari (reusite si esuate) -> FailedLoginRule
-- -----------------------------------------------------------------------------
CREATE AUDIT POLICY vault_logon_pol ACTIONS LOGON;
AUDIT POLICY vault_logon_pol;

-- -----------------------------------------------------------------------------
-- 2. Acces la tabelele sensibile -> SensitiveDataAccessRule, MassExtractionRule
-- -----------------------------------------------------------------------------
CREATE AUDIT POLICY vault_sensitive_select_pol
  ACTIONS SELECT ON vault_owner.payments,
          SELECT ON vault_owner.artwork_documents;
AUDIT POLICY vault_sensitive_select_pol;

-- -----------------------------------------------------------------------------
-- 3. Modificari de date -> BidManipulationRule, UnusualActivityRule
-- -----------------------------------------------------------------------------
CREATE AUDIT POLICY vault_dml_pol
  ACTIONS INSERT ON vault_owner.bids,
          UPDATE ON vault_owner.bids,
          DELETE ON vault_owner.bids,
          UPDATE ON vault_owner.auctions,
          DELETE ON vault_owner.auctions,
          INSERT ON vault_owner.payments,
          UPDATE ON vault_owner.payments,
          DELETE ON vault_owner.payments;
AUDIT POLICY vault_dml_pol;

-- -----------------------------------------------------------------------------
-- 4. Privilegii si useri -> PrivilegeChangeRule
-- -----------------------------------------------------------------------------
CREATE AUDIT POLICY vault_priv_pol
  ACTIONS GRANT, REVOKE,
          CREATE USER, ALTER USER, DROP USER,
          CREATE ROLE, ALTER ROLE, DROP ROLE;
AUDIT POLICY vault_priv_pol;

-- -----------------------------------------------------------------------------
-- 5. Modificari de schema -> PrivilegeChangeRule
-- -----------------------------------------------------------------------------
CREATE AUDIT POLICY vault_ddl_pol
  ACTIONS CREATE TABLE, ALTER TABLE, DROP TABLE, TRUNCATE TABLE;
AUDIT POLICY vault_ddl_pol;

-- -----------------------------------------------------------------------------
-- 6. Orice actiune ESUATA a aplicatiei si a analistului
--    Prinde erorile ORA-00942 / ORA-01031 din SQL injection si Unauthorized Access.
-- -----------------------------------------------------------------------------
CREATE AUDIT POLICY vault_fail_pol ACTIONS ALL;
AUDIT POLICY vault_fail_pol BY vault_app, vault_analyst WHENEVER NOT SUCCESSFUL;

-- Nota: modificarile politicilor de audit (CREATE/ALTER/DROP AUDIT POLICY, AUDIT,
-- NOAUDIT) sunt auditate obligatoriu de Oracle, nu necesita politica proprie.
-- Citirea auditului de catre VAULT_SIEM NU e auditata aici, ca sa nu apara o bucla
-- (SIEM-ul si-ar citi propriile interogari la fiecare ciclu).

-- -----------------------------------------------------------------------------
-- 7. Fine-Grained Auditing: se creeaza in 04b_fga.sql, ca VAULT_OWNER
--    (DBMS_FGA da ORA-01031 pentru VAULT_SEC pe tabelele altei scheme)
-- -----------------------------------------------------------------------------

-- -----------------------------------------------------------------------------
-- 8. Modul de scriere al auditului: nu se configureaza. In Oracle AI Database 26ai
--    modul AUDIT_TRAIL_WRITE_MODE a fost eliminat (constanta nu mai exista).
-- -----------------------------------------------------------------------------

-- -----------------------------------------------------------------------------
-- 9. Verificare
-- -----------------------------------------------------------------------------
PROMPT
PROMPT Politici active:
COLUMN policy_name    FORMAT A30
COLUMN enabled_option FORMAT A18
COLUMN entity_name    FORMAT A18
COLUMN success        FORMAT A8
COLUMN failure        FORMAT A8
SELECT policy_name, enabled_option, entity_name, success, failure
  FROM audit_unified_enabled_policies
 WHERE policy_name LIKE 'VAULT\_%' ESCAPE '\'
 ORDER BY policy_name, entity_name;

PROMPT
PROMPT OK. Testeaza manual (vezi mesajul cu pasii), apoi citeste auditul ca VAULT_SIEM.

EXIT
