-- =============================================================================
-- The Vault | 03_seed_data.sql
-- Date sintetice de baza: 4 roluri si 50 useri. Se ruleaza ca VAULT_OWNER, dupa
-- 02_schema.sql. Operele si licitatiile deschise vin din 05_artworks_data.sql, iar
-- ofertele, licitatiile incheiate, platile si documentele din 06_artworks_activity.sql.
--
--   docker cp scripts/setup/03_seed_data.sql oracle-db:/tmp/
--   docker exec -it oracle-db sqlplus vault_owner@//localhost:1521/ORCLPDB1 @/tmp/03_seed_data.sql
-- =============================================================================

SET ECHO OFF
SET VERIFY OFF
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

PROMPT === The Vault: date sintetice ===

INSERT INTO roles (role_name) VALUES ('ADMIN');
INSERT INTO roles (role_name) VALUES ('CURATOR');
INSERT INTO roles (role_name) VALUES ('SELLER');
INSERT INTO roles (role_name) VALUES ('BIDDER');

-- Numele sunt inventate.
-- user001 = ADMIN, 002-003 = CURATOR, 004-013 = SELLER, 014-050 = BIDDER
INSERT INTO users (username, full_name, email, password_hash, role_id)
SELECT 'user' || LPAD(n, 3, '0'),
       full_name,
       LOWER(REPLACE(full_name, ' ', '.')) || '@thevault.example',
       RAWTOHEX(STANDARD_HASH('Pw' || n, 'SHA256')),
       (SELECT role_id FROM roles
         WHERE role_name = CASE WHEN n = 1  THEN 'ADMIN'
                                WHEN n <= 3 THEN 'CURATOR'
                                WHEN n <= 13 THEN 'SELLER'
                                ELSE 'BIDDER' END)
  FROM (
  SELECT 1 n, 'Helena Marsh' full_name FROM dual UNION ALL
  SELECT 2 n, 'Tobias Renner' full_name FROM dual UNION ALL
  SELECT 3 n, 'Ingrid Solberg' full_name FROM dual UNION ALL
  SELECT 4 n, 'Marcus Whitfield' full_name FROM dual UNION ALL
  SELECT 5 n, 'Camille Durand' full_name FROM dual UNION ALL
  SELECT 6 n, 'Rafael Ortega' full_name FROM dual UNION ALL
  SELECT 7 n, 'Sofia Lindgren' full_name FROM dual UNION ALL
  SELECT 8 n, 'Daniel Ashworth' full_name FROM dual UNION ALL
  SELECT 9 n, 'Priya Raman' full_name FROM dual UNION ALL
  SELECT 10 n, 'Lorenzo Bianchi' full_name FROM dual UNION ALL
  SELECT 11 n, 'Amara Nwosu' full_name FROM dual UNION ALL
  SELECT 12 n, 'Viktor Hale' full_name FROM dual UNION ALL
  SELECT 13 n, 'Elena Petrescu' full_name FROM dual UNION ALL
  SELECT 14 n, 'James Calloway' full_name FROM dual UNION ALL
  SELECT 15 n, 'Mei Tanaka' full_name FROM dual UNION ALL
  SELECT 16 n, 'Oliver Grant' full_name FROM dual UNION ALL
  SELECT 17 n, 'Fatima Zahra' full_name FROM dual UNION ALL
  SELECT 18 n, 'Lucas Moreira' full_name FROM dual UNION ALL
  SELECT 19 n, 'Hannah Vogel' full_name FROM dual UNION ALL
  SELECT 20 n, 'Samuel Adeyemi' full_name FROM dual UNION ALL
  SELECT 21 n, 'Clara Jensen' full_name FROM dual UNION ALL
  SELECT 22 n, 'Andrei Popa' full_name FROM dual UNION ALL
  SELECT 23 n, 'Naomi Feldman' full_name FROM dual UNION ALL
  SELECT 24 n, 'Henry Lockwood' full_name FROM dual UNION ALL
  SELECT 25 n, 'Isabel Navarro' full_name FROM dual UNION ALL
  SELECT 26 n, 'Kenji Mori' full_name FROM dual UNION ALL
  SELECT 27 n, 'Laura Hennessy' full_name FROM dual UNION ALL
  SELECT 28 n, 'Omar Haddad' full_name FROM dual UNION ALL
  SELECT 29 n, 'Julia Novak' full_name FROM dual UNION ALL
  SELECT 30 n, 'Peter Van Dalen' full_name FROM dual UNION ALL
  SELECT 31 n, 'Yasmin Karim' full_name FROM dual UNION ALL
  SELECT 32 n, 'Thomas Erikson' full_name FROM dual UNION ALL
  SELECT 33 n, 'Bianca Ferri' full_name FROM dual UNION ALL
  SELECT 34 n, 'Nathan Brooks' full_name FROM dual UNION ALL
  SELECT 35 n, 'Anika Sharma' full_name FROM dual UNION ALL
  SELECT 36 n, 'Felix Baumann' full_name FROM dual UNION ALL
  SELECT 37 n, 'Ruth Okonkwo' full_name FROM dual UNION ALL
  SELECT 38 n, 'Gabriel Santos' full_name FROM dual UNION ALL
  SELECT 39 n, 'Maria Ionescu' full_name FROM dual UNION ALL
  SELECT 40 n, 'Edward Sinclair' full_name FROM dual UNION ALL
  SELECT 41 n, 'Leila Mansour' full_name FROM dual UNION ALL
  SELECT 42 n, 'Hugo Lefevre' full_name FROM dual UNION ALL
  SELECT 43 n, 'Grace Kimani' full_name FROM dual UNION ALL
  SELECT 44 n, 'Stefan Dragan' full_name FROM dual UNION ALL
  SELECT 45 n, 'Emma Thornton' full_name FROM dual UNION ALL
  SELECT 46 n, 'Diego Ramos' full_name FROM dual UNION ALL
  SELECT 47 n, 'Astrid Nilsen' full_name FROM dual UNION ALL
  SELECT 48 n, 'Patrick Doyle' full_name FROM dual UNION ALL
  SELECT 49 n, 'Zara Hussain' full_name FROM dual UNION ALL
  SELECT 50 n, 'William Archer' full_name FROM dual
  )
 ORDER BY n;

COMMIT;

PROMPT
PROMPT --- Numar de randuri ---
SELECT 'ROLES' tabel, COUNT(*) randuri FROM roles
UNION ALL SELECT 'USERS', COUNT(*) FROM users;

PROMPT
PROMPT OK. Urmeaza 05_artworks_data.sql, apoi 06_artworks_activity.sql (tot ca VAULT_OWNER).

EXIT
