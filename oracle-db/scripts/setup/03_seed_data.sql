-- =============================================================================
-- The Vault | 03_seed_data.sql
-- Date sintetice: 50 useri, 30 opere, 20 licitatii, 300 oferte, 8 plati,
-- 60 documente. Se ruleaza ca VAULT_OWNER, dupa 02_schema.sql.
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

-- user001 = ADMIN, 002-003 = CURATOR, 004-013 = SELLER, 014-050 = BIDDER
INSERT INTO users (username, email, password_hash, role_id)
SELECT 'user' || LPAD(n, 3, '0'),
       'user' || LPAD(n, 3, '0') || '@thevault.example',
       RAWTOHEX(STANDARD_HASH('Pw' || n, 'SHA256')),
       (SELECT role_id FROM roles
         WHERE role_name = CASE WHEN n = 1  THEN 'ADMIN'
                                WHEN n <= 3 THEN 'CURATOR'
                                WHEN n <= 13 THEN 'SELLER'
                                ELSE 'BIDDER' END)
  FROM (SELECT LEVEL n FROM dual CONNECT BY LEVEL <= 50);

-- 30 opere, proprietari = vanzatorii (user004..user013)
INSERT INTO artworks (title, artist, creation_year, estimated_value, owner_id)
SELECT 'Untitled Composition ' || LPAD(n, 2, '0'),
       CASE MOD(n, 5) WHEN 0 THEN 'A. Moreau'
                      WHEN 1 THEN 'L. Vasquez'
                      WHEN 2 THEN 'K. Nakamura'
                      WHEN 3 THEN 'E. Lindqvist'
                      ELSE 'M. Okafor' END,
       1850 + TRUNC(DBMS_RANDOM.VALUE(0, 170)),
       ROUND(DBMS_RANDOM.VALUE(50000, 5000000), 2),
       (SELECT user_id FROM users
         WHERE username = 'user' || LPAD(MOD(n, 10) + 4, 3, '0'))
  FROM (SELECT LEVEL n FROM dual CONNECT BY LEVEL <= 30);

-- 20 licitatii: primele 8 inchise, urmatoarele 12 deschise
INSERT INTO auctions (artwork_id, start_price, start_time, end_time, status)
SELECT artwork_id,
       ROUND(estimated_value * 0.3, 2),
       CASE WHEN rn <= 8 THEN SYSTIMESTAMP - INTERVAL '20' DAY
            ELSE SYSTIMESTAMP - INTERVAL '2' DAY END,
       CASE WHEN rn <= 8 THEN SYSTIMESTAMP - INTERVAL '5' DAY
            ELSE SYSTIMESTAMP + INTERVAL '5' DAY END,
       CASE WHEN rn <= 8 THEN 'CLOSED' ELSE 'OPEN' END
  FROM (SELECT artwork_id, estimated_value,
               ROW_NUMBER() OVER (ORDER BY artwork_id) rn
          FROM artworks)
 WHERE rn <= 20;

-- 300 oferte: licitatia si ofertantul rezulta deterministic, suma e aleatoare
INSERT INTO bids (auction_id, bidder_id, amount, bid_time)
SELECT a.auction_id,
       b.user_id,
       ROUND(a.start_price * (1 + DBMS_RANDOM.VALUE(0.01, 1.0)), 2),
       a.start_time + NUMTODSINTERVAL(DBMS_RANDOM.VALUE(1, 40), 'HOUR')
  FROM (SELECT LEVEL n FROM dual CONNECT BY LEVEL <= 300) g
  JOIN (SELECT auction_id, start_price, start_time,
               ROW_NUMBER() OVER (ORDER BY auction_id) ra
          FROM auctions) a ON a.ra = MOD(g.n, 20) + 1
  JOIN (SELECT user_id, ROW_NUMBER() OVER (ORDER BY user_id) rb
          FROM users
         WHERE role_id = (SELECT role_id FROM roles WHERE role_name = 'BIDDER')) b
    ON b.rb = MOD(g.n * 7, 37) + 1;

-- Plati (sintetice) pentru licitatiile inchise: castigatorul = oferta maxima
INSERT INTO payments (auction_id, user_id, amount, card_last4, iban, status)
SELECT a.auction_id,
       (SELECT bidder_id FROM bids b WHERE b.auction_id = a.auction_id
         ORDER BY b.amount DESC FETCH FIRST 1 ROW ONLY),
       (SELECT MAX(amount) FROM bids b WHERE b.auction_id = a.auction_id),
       LPAD(TRUNC(DBMS_RANDOM.VALUE(0, 10000)), 4, '0'),
       'RO49VALT' || TO_CHAR(TRUNC(DBMS_RANDOM.VALUE(0, 1E16)), 'FM0000000000000000'),
       'PAID'
  FROM auctions a
 WHERE a.status = 'CLOSED';

-- Doua documente pentru fiecare opera
INSERT INTO artwork_documents (artwork_id, doc_type, provenance_text, authenticity_cert)
SELECT a.artwork_id,
       d.t,
       'Synthetic provenance record for ' || a.title,
       'CERT-' || TO_CHAR(a.artwork_id, 'FM0000') || '-' || d.t
  FROM artworks a
 CROSS JOIN (SELECT 'CERTIFICATE' t FROM dual
             UNION ALL SELECT 'PROVENANCE' FROM dual) d;

COMMIT;

PROMPT
PROMPT --- Numar de randuri ---
SELECT 'ROLES' tabel,             COUNT(*) randuri FROM roles
UNION ALL SELECT 'USERS',             COUNT(*) FROM users
UNION ALL SELECT 'ARTWORKS',          COUNT(*) FROM artworks
UNION ALL SELECT 'AUCTIONS',          COUNT(*) FROM auctions
UNION ALL SELECT 'BIDS',              COUNT(*) FROM bids
UNION ALL SELECT 'PAYMENTS',          COUNT(*) FROM payments
UNION ALL SELECT 'ARTWORK_DOCUMENTS', COUNT(*) FROM artwork_documents;

PROMPT
PROMPT OK. Acum blocheaza contul owner (ruleaza ca SYSDBA, in ORCLPDB1):
PROMPT   ALTER USER vault_owner ACCOUNT LOCK;

EXIT
