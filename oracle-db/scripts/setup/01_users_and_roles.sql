-- =============================================================================
-- The Vault | 01_users_and_roles.sql
-- Conturi Oracle, roluri si profiluri. Se ruleaza ca SYSDBA.
--
-- Rulare (din host, container = oracle-db):
--   docker cp scripts/setup/01_users_and_roles.sql oracle-db:/tmp/
--   docker cp scripts/setup/passwords.sql oracle-db:/tmp/
--   docker exec -it oracle-db sqlplus / as sysdba @/tmp/01_users_and_roles.sql
--
-- Parolele sunt in passwords.sql (ignorat de Git; model: passwords.sql.example).
-- Respecta ORA12C_STRONG_VERIFY_FUNCTION (min. 9 caractere, cate 2 litere mari,
-- litere mici, cifre, caractere speciale). Fara ghilimele duble si fara &.
--
-- Granturile pe tabele (ROLE_VAULT_APP, ROLE_VAULT_ANALYST) NU sunt aici:
-- tabelele nu exista inca. Ele se dau la sfarsitul lui 02_schema.sql.
-- =============================================================================

SET ECHO OFF
SET VERIFY OFF
SET DEFINE ON
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DEFINE pdb_name = ORCLPDB1

-- Defineste pw_owner, pw_app, pw_anlst, pw_siem, pw_store, pw_sec
@@passwords.sql

PROMPT
PROMPT === The Vault: conturi si roluri ===
PROMPT

-- -----------------------------------------------------------------------------
-- 0. Context si verificari preliminare
-- -----------------------------------------------------------------------------
ALTER SESSION SET CONTAINER = &pdb_name;

DECLARE
  v_cnt PLS_INTEGER;
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> UPPER('&pdb_name') THEN
    RAISE_APPLICATION_ERROR(-20001, 'Nu esti in PDB-ul &pdb_name');
  END IF;

  SELECT COUNT(*) INTO v_cnt FROM dba_objects
   WHERE owner = 'SYS' AND object_name = 'ORA12C_STRONG_VERIFY_FUNCTION';
  IF v_cnt = 0 THEN
    RAISE_APPLICATION_ERROR(-20002,
      'Lipseste ORA12C_STRONG_VERIFY_FUNCTION (ruleaza ?/rdbms/admin/catpvf.sql)');
  END IF;

  SELECT COUNT(*) INTO v_cnt FROM dba_tablespaces WHERE tablespace_name = 'USERS';
  IF v_cnt = 0 THEN
    RAISE_APPLICATION_ERROR(-20003, 'Lipseste tablespace-ul USERS');
  END IF;

  SELECT COUNT(*) INTO v_cnt FROM dba_users WHERE username LIKE 'VAULT\_%' ESCAPE '\';
  IF v_cnt > 0 THEN
    RAISE_APPLICATION_ERROR(-20004,
      'Exista deja conturi VAULT_*. Foloseste sectiunea de rollback de la sfarsit.');
  END IF;
END;
/

-- Curata profilurile si rolurile ramase dintr-o rulare esuata (daca exista)
BEGIN
  FOR r IN (SELECT 'DROP ROLE ' || role AS stmt FROM dba_roles
             WHERE role IN ('ROLE_VAULT_APP', 'ROLE_VAULT_ANALYST')) LOOP
    EXECUTE IMMEDIATE r.stmt;
  END LOOP;
  FOR p IN (SELECT DISTINCT 'DROP PROFILE ' || profile AS stmt FROM dba_profiles
             WHERE profile IN ('VAULT_APP_PROFILE', 'VAULT_STRONG_PROFILE')) LOOP
    EXECUTE IMMEDIATE p.stmt;
  END LOOP;
END;
/

-- -----------------------------------------------------------------------------
-- 1. Profiluri
-- -----------------------------------------------------------------------------
-- Profil pentru contul aplicatiei: blocare dupa 10 logari esuate, deblocare
-- automata dupa 1 minut (1/1440 dintr-o zi). Parola nu expira, ca sa nu pice
-- aplicatia. Compromis de mentionat in lucrare: un atacator poate bloca aplicatia
-- cu logari gresite repetate (securitate vs. disponibilitate).
CREATE PROFILE vault_app_profile LIMIT
  FAILED_LOGIN_ATTEMPTS 10
  PASSWORD_LOCK_TIME    1/1440
  PASSWORD_LIFE_TIME    UNLIMITED
  SESSIONS_PER_USER     UNLIMITED;

-- Profil pentru conturile nominale / administrative: parole complexe + expirare.
-- Pragul de 10 logari esuate e ales ca sa NU intre in conflict cu FailedLoginRule
-- (prag 5 in 2 minute): scenariul "Suspicious Login" are nevoie de 5+ esecuri
-- urmate de o logare corecta, iar contul nu trebuie sa fie deja blocat.
CREATE PROFILE vault_strong_profile LIMIT
  FAILED_LOGIN_ATTEMPTS    10
  PASSWORD_LOCK_TIME       1/1440
  PASSWORD_LIFE_TIME       180
  PASSWORD_GRACE_TIME      7
  PASSWORD_REUSE_TIME      365
  PASSWORD_REUSE_MAX       5
  PASSWORD_VERIFY_FUNCTION ORA12C_STRONG_VERIFY_FUNCTION;

-- -----------------------------------------------------------------------------
-- 2. Roluri (goale deocamdata; granturile pe tabele vin dupa 02_schema.sql)
-- -----------------------------------------------------------------------------
CREATE ROLE role_vault_app;
CREATE ROLE role_vault_analyst;

-- -----------------------------------------------------------------------------
-- 3. Conturi
-- -----------------------------------------------------------------------------
-- VAULT_OWNER: detine schema si tabelele. Folosit doar de scripturile de
-- instalare; se blocheaza dupa setup (vezi sfarsitul fisierului).
CREATE USER vault_owner IDENTIFIED BY "&pw_owner"
  DEFAULT TABLESPACE users
  TEMPORARY TABLESPACE temp
  QUOTA 200M ON users
  PROFILE vault_strong_profile;
GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE, CREATE TRIGGER TO vault_owner;

-- VAULT_APP: contul aplicatiei web. Acces doar prin ROLE_VAULT_APP.
CREATE USER vault_app IDENTIFIED BY "&pw_app"
  DEFAULT TABLESPACE users
  TEMPORARY TABLESPACE temp
  QUOTA 0 ON users
  PROFILE vault_app_profile;
GRANT CREATE SESSION TO vault_app;
GRANT role_vault_app TO vault_app;

-- VAULT_ANALYST: angajat legitim cu acces larg la date sensibile (scenariul insider).
CREATE USER vault_analyst IDENTIFIED BY "&pw_anlst"
  DEFAULT TABLESPACE users
  TEMPORARY TABLESPACE temp
  QUOTA 0 ON users
  PROFILE vault_strong_profile;
GRANT CREATE SESSION TO vault_analyst;
GRANT role_vault_analyst TO vault_analyst;

-- VAULT_SIEM: cititorul mini-SIEM-ului (audit + cateva vederi de dictionar).
CREATE USER vault_siem IDENTIFIED BY "&pw_siem"
  DEFAULT TABLESPACE users
  TEMPORARY TABLESPACE temp
  QUOTA 0 ON users
  PROFILE vault_strong_profile;
GRANT CREATE SESSION TO vault_siem;
GRANT AUDIT_VIEWER TO vault_siem;
GRANT SELECT ON sys.dba_users     TO vault_siem;
GRANT SELECT ON sys.dba_tab_privs TO vault_siem;
GRANT SELECT ON sys.v_$session    TO vault_siem;   -- vizibil ca V$SESSION

-- VAULT_SIEM_STORE: detine SIEM_EVENTS si tabelele de alerte (mini-SIEM scrie aici).
CREATE USER vault_siem_store IDENTIFIED BY "&pw_store"
  DEFAULT TABLESPACE users
  TEMPORARY TABLESPACE temp
  QUOTA 100M ON users
  PROFILE vault_strong_profile;
GRANT CREATE SESSION, CREATE TABLE TO vault_siem_store;

-- VAULT_SEC: administreaza politicile de audit si nimic altceva.
CREATE USER vault_sec IDENTIFIED BY "&pw_sec"
  DEFAULT TABLESPACE users
  TEMPORARY TABLESPACE temp
  QUOTA 0 ON users
  PROFILE vault_strong_profile;
GRANT CREATE SESSION TO vault_sec;
GRANT AUDIT_ADMIN TO vault_sec;

-- -----------------------------------------------------------------------------
-- 4. Verificare
-- -----------------------------------------------------------------------------
PROMPT
PROMPT --- Conturi create ---
COLUMN username FORMAT A18
COLUMN account_status FORMAT A16
COLUMN profile FORMAT A22
SELECT username, account_status, profile
  FROM dba_users
 WHERE username LIKE 'VAULT\_%' ESCAPE '\'
 ORDER BY username;

PROMPT
PROMPT --- Privilegii de sistem ---
COLUMN grantee FORMAT A18
COLUMN privilege FORMAT A22
SELECT grantee, privilege
  FROM dba_sys_privs
 WHERE grantee LIKE 'VAULT\_%' ESCAPE '\'
 ORDER BY grantee, privilege;

PROMPT
PROMPT --- Roluri acordate ---
COLUMN granted_role FORMAT A22
SELECT grantee, granted_role
  FROM dba_role_privs
 WHERE grantee LIKE 'VAULT\_%' ESCAPE '\'
 ORDER BY grantee, granted_role;

PROMPT
PROMPT --- Granturi pe obiecte SYS (VAULT_SIEM) ---
COLUMN table_name FORMAT A22
SELECT grantee, owner, table_name, privilege
  FROM dba_tab_privs
 WHERE grantee = 'VAULT_SIEM'
 ORDER BY table_name;

PROMPT
PROMPT OK. Urmeaza 02_schema.sql (ruleaza-l ca VAULT_OWNER).
PROMPT Dupa 06_artworks_activity.sql si 04b_fga.sql, blocheaza contul owner:
PROMPT   ALTER USER vault_owner ACCOUNT LOCK;
PROMPT

-- =============================================================================
-- ROLLBACK (comentat). Ruleaza manual doar daca vrei sa o iei de la capat.
-- Sterge si schema/tabelele lui VAULT_OWNER si VAULT_SIEM_STORE (CASCADE).
-- =============================================================================
-- ALTER SESSION SET CONTAINER = &pdb_name;
-- DROP USER vault_sec         CASCADE;
-- DROP USER vault_siem_store  CASCADE;
-- DROP USER vault_siem        CASCADE;
-- DROP USER vault_analyst     CASCADE;
-- DROP USER vault_app         CASCADE;
-- DROP USER vault_owner       CASCADE;
-- DROP ROLE role_vault_analyst;
-- DROP ROLE role_vault_app;
-- DROP PROFILE vault_strong_profile;
-- DROP PROFILE vault_app_profile;

EXIT
