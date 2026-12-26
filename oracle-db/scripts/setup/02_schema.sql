-- =============================================================================
-- The Vault | 02_schema.sql
-- Tabelele aplicatiei + granturile pe roluri. Se ruleaza ca VAULT_OWNER.
--
--   docker cp scripts/setup/02_schema.sql oracle-db:/tmp/
--   docker exec -it oracle-db sqlplus vault_owner@//localhost:1521/ORCLPDB1 @/tmp/02_schema.sql
-- =============================================================================

SET ECHO OFF
SET VERIFY OFF
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

PROMPT === The Vault: schema ===

CREATE TABLE roles (
  role_id    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  role_name  VARCHAR2(30) NOT NULL UNIQUE
);

CREATE TABLE users (
  user_id        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  username       VARCHAR2(50)  NOT NULL UNIQUE,
  full_name      VARCHAR2(100) NOT NULL,
  email          VARCHAR2(120) NOT NULL UNIQUE,
  password_hash  VARCHAR2(100) NOT NULL,
  role_id        NUMBER NOT NULL REFERENCES roles (role_id),
  status         VARCHAR2(10) DEFAULT 'ACTIVE' NOT NULL
                   CHECK (status IN ('ACTIVE', 'LOCKED', 'DISABLED')),
  created_at     TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

CREATE TABLE artworks (
  artwork_id       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  title            VARCHAR2(150) NOT NULL,
  artist           VARCHAR2(100) NOT NULL,
  creation_year    NUMBER(4),
  estimated_value  NUMBER(12,2) NOT NULL CHECK (estimated_value > 0),
  owner_id         NUMBER NOT NULL REFERENCES users (user_id)
);

CREATE TABLE auctions (
  auction_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  artwork_id   NUMBER NOT NULL REFERENCES artworks (artwork_id),
  start_price  NUMBER(12,2) NOT NULL CHECK (start_price > 0),
  start_time   TIMESTAMP NOT NULL,
  end_time     TIMESTAMP NOT NULL,
  status       VARCHAR2(10) DEFAULT 'SCHEDULED' NOT NULL
                 CHECK (status IN ('SCHEDULED', 'OPEN', 'CLOSED')),
  CONSTRAINT auctions_time_ck CHECK (end_time > start_time)
);

CREATE TABLE bids (
  bid_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  auction_id  NUMBER NOT NULL REFERENCES auctions (auction_id),
  bidder_id   NUMBER NOT NULL REFERENCES users (user_id),
  amount      NUMBER(12,2) NOT NULL CHECK (amount > 0),
  bid_time    TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- SENSIBIL: date de plata (toate sintetice)
CREATE TABLE payments (
  payment_id  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  auction_id  NUMBER NOT NULL REFERENCES auctions (auction_id),
  user_id     NUMBER NOT NULL REFERENCES users (user_id),
  amount      NUMBER(12,2) NOT NULL CHECK (amount > 0),
  card_last4  CHAR(4) NOT NULL,
  iban        VARCHAR2(34) NOT NULL,
  status      VARCHAR2(10) DEFAULT 'PENDING' NOT NULL
                CHECK (status IN ('PENDING', 'PAID', 'FAILED'))
);

-- SENSIBIL: autenticitate si provenienta
CREATE TABLE artwork_documents (
  doc_id             NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  artwork_id         NUMBER NOT NULL REFERENCES artworks (artwork_id),
  doc_type           VARCHAR2(15) NOT NULL
                       CHECK (doc_type IN ('CERTIFICATE', 'PROVENANCE', 'APPRAISAL')),
  provenance_text    VARCHAR2(1000),
  authenticity_cert  VARCHAR2(200)
);

-- Indexuri pe cheile straine
CREATE INDEX users_role_ix     ON users (role_id);
CREATE INDEX artworks_owner_ix ON artworks (owner_id);
CREATE INDEX auctions_art_ix   ON auctions (artwork_id);
CREATE INDEX bids_auction_ix   ON bids (auction_id);
CREATE INDEX bids_bidder_ix    ON bids (bidder_id);
CREATE INDEX payments_auc_ix   ON payments (auction_id);
CREATE INDEX payments_user_ix  ON payments (user_id);
CREATE INDEX docs_artwork_ix   ON artwork_documents (artwork_id);

-- -----------------------------------------------------------------------------
-- Granturi pe roluri
-- -----------------------------------------------------------------------------
-- Aplicatia web: fara acces la PAYMENTS si ARTWORK_DOCUMENTS (tinta scenariului
-- "Unauthorized Access"). UPDATE pe BIDS e o slabiciune INTENTIONATA, ca sa
-- poata reusi scenariul "Bid Manipulation"; in lucrare se mentioneaza ca
-- varianta sigura nu l-ar acorda.
GRANT SELECT ON roles    TO role_vault_app;
GRANT SELECT ON users    TO role_vault_app;
GRANT SELECT ON artworks TO role_vault_app;
GRANT SELECT ON auctions TO role_vault_app;
GRANT SELECT, INSERT, UPDATE ON bids TO role_vault_app;

-- Analistul: citire larga, inclusiv date sensibile (scenariul insider).
GRANT SELECT ON artworks          TO role_vault_analyst;
GRANT SELECT ON auctions          TO role_vault_analyst;
GRANT SELECT ON bids              TO role_vault_analyst;
GRANT SELECT ON payments          TO role_vault_analyst;
GRANT SELECT ON artwork_documents TO role_vault_analyst;

PROMPT
PROMPT --- Tabele create ---
SELECT table_name FROM user_tables ORDER BY table_name;

PROMPT
PROMPT OK. Urmeaza 03_seed_data.sql (tot ca VAULT_OWNER).

EXIT
