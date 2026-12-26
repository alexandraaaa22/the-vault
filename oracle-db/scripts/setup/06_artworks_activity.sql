-- =============================================================================
-- The Vault | 06_artworks_activity.sql
-- Activitate sintetica pentru operele din 05_artworks_data.sql, necesara pentru
-- scenariile de securitate: 8 licitatii incheiate, 12 oferte pe licitatie,
-- 8 plati, 2 documente pe opera. Se ruleaza ca VAULT_OWNER, dupa 05.
--
--   docker cp scripts/setup/06_artworks_activity.sql oracle-db:/tmp/
--   docker exec -it oracle-db sqlplus vault_owner@//localhost:1521/ORCLPDB1 @/tmp/06_artworks_activity.sql
--
-- Licitatiile incheiate sunt randuri noi, din trecut; cele deschise nu se modifica,
-- deci toate operele raman pe pagina web. Eventualele
-- opere "Untitled Composition" (date vechi) nu sunt atinse.
-- Se ruleaza o singura data: daca activitatea exista deja, se opreste fara modificari.
-- =============================================================================

SET ECHO OFF
SET VERIFY OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

PROMPT === The Vault: activitate pentru operele reale ===

DECLARE
  c_closed  CONSTANT PLS_INTEGER := 8;   -- licitatii incheiate (si plati)
  c_bids    CONSTANT PLS_INTEGER := 12;  -- oferte pe licitatie
  v_now     TIMESTAMP := CAST(SYSTIMESTAMP AS TIMESTAMP);
  v_works   PLS_INTEGER;
  v_aucs    PLS_INTEGER;
  v_found   PLS_INTEGER;

  PROCEDURE check_rows(p_table VARCHAR2, p_got NUMBER, p_want NUMBER) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_table, 20) || p_got || ' randuri adaugate');
    IF p_got <> p_want THEN
      RAISE_APPLICATION_ERROR(-20001,
        p_table || ': asteptat ' || p_want || ', obtinut ' || p_got);
    END IF;
  END;
BEGIN
  SELECT COUNT(*) INTO v_works
    FROM artworks WHERE title NOT LIKE 'Untitled Composition %';
  IF v_works < c_closed THEN
    RAISE_APPLICATION_ERROR(-20002, 'Operele lipsesc. Ruleaza intai 05_artworks_data.sql.');
  END IF;

  -- Oprire daca exista deja oferte, licitatii incheiate sau documente
  SELECT (SELECT COUNT(*)
            FROM auctions a
            JOIN artworks w ON w.artwork_id = a.artwork_id
           WHERE w.title NOT LIKE 'Untitled Composition %'
             AND (a.status = 'CLOSED'
                  OR EXISTS (SELECT 1 FROM bids b WHERE b.auction_id = a.auction_id)))
       + (SELECT COUNT(*)
            FROM artwork_documents d
            JOIN artworks w ON w.artwork_id = d.artwork_id
           WHERE w.title NOT LIKE 'Untitled Composition %')
    INTO v_found FROM dual;
  IF v_found > 0 THEN
    RAISE_APPLICATION_ERROR(-20003, 'Activitatea exista deja. Nu s-a modificat nimic.');
  END IF;

  -- Licitatii incheiate: au durat 15 zile si s-au terminat acum 30 de zile
  INSERT INTO auctions (artwork_id, start_price, start_time, end_time, status)
  SELECT artwork_id, ROUND(estimated_value * 0.3, 2),
         v_now - INTERVAL '45' DAY, v_now - INTERVAL '30' DAY, 'CLOSED'
    FROM (SELECT artwork_id, estimated_value,
                 ROW_NUMBER() OVER (ORDER BY artwork_id) rn
            FROM artworks
           WHERE title NOT LIKE 'Untitled Composition %')
   WHERE rn <= c_closed;
  check_rows('AUCTIONS', SQL%ROWCOUNT, c_closed);

  SELECT COUNT(*) INTO v_aucs
    FROM auctions a
    JOIN artworks w ON w.artwork_id = a.artwork_id
   WHERE w.title NOT LIKE 'Untitled Composition %'
     AND a.status IN ('OPEN', 'CLOSED');

  -- Oferte: suma si ora cresc de la o oferta la alta; ora nu depaseste prezentul
  -- sau inchiderea licitatiei. Ofertantii sunt diferiti in cadrul unei licitatii.
  INSERT INTO bids (auction_id, bidder_id, amount, bid_time)
  SELECT a.auction_id, u.user_id,
         ROUND(a.start_price * (1 + 0.05 * k.n + DBMS_RANDOM.VALUE(0, 0.04)), 2),
         a.start_time + (LEAST(a.end_time, v_now) - a.start_time)
                        * ((k.n - DBMS_RANDOM.VALUE(0, 0.9)) / (c_bids + 1))
    FROM (SELECT x.auction_id, x.start_price, x.start_time, x.end_time,
                 ROW_NUMBER() OVER (ORDER BY x.auction_id) ra
            FROM auctions x
            JOIN artworks w ON w.artwork_id = x.artwork_id
           WHERE w.title NOT LIKE 'Untitled Composition %'
             AND x.status IN ('OPEN', 'CLOSED')) a
   CROSS JOIN (SELECT LEVEL n FROM dual CONNECT BY LEVEL <= c_bids) k
    JOIN (SELECT us.user_id,
                 ROW_NUMBER() OVER (ORDER BY us.user_id) rb,
                 COUNT(*) OVER () total
            FROM users us
            JOIN roles r ON r.role_id = us.role_id
           WHERE r.role_name = 'BIDDER') u
      ON u.rb = MOD(a.ra * c_bids + k.n, u.total) + 1;
  check_rows('BIDS', SQL%ROWCOUNT, v_aucs * c_bids);

  -- Plati (sintetice): castigatorul = oferta maxima
  INSERT INTO payments (auction_id, user_id, amount, card_last4, iban, status)
  SELECT win.auction_id, win.bidder_id, win.amount,
         LPAD(TRUNC(DBMS_RANDOM.VALUE(0, 10000)), 4, '0'),
         'RO49VALT' || TO_CHAR(TRUNC(DBMS_RANDOM.VALUE(0, 1E16)), 'FM0000000000000000'),
         'PAID'
    FROM (SELECT b.auction_id, b.bidder_id, b.amount,
                 ROW_NUMBER() OVER (PARTITION BY b.auction_id
                                    ORDER BY b.amount DESC, b.bid_id) rn
            FROM bids b
            JOIN auctions a ON a.auction_id = b.auction_id
            JOIN artworks w ON w.artwork_id = a.artwork_id
           WHERE a.status = 'CLOSED'
             AND w.title NOT LIKE 'Untitled Composition %') win
   WHERE win.rn = 1;
  check_rows('PAYMENTS', SQL%ROWCOUNT, c_closed);

  -- Doua documente pentru fiecare opera
  INSERT INTO artwork_documents (artwork_id, doc_type, provenance_text, authenticity_cert)
  SELECT w.artwork_id, d.t,
         'Synthetic provenance record for ' || w.title,
         'CERT-' || TO_CHAR(w.artwork_id, 'FM0000') || '-' || d.t
    FROM artworks w
   CROSS JOIN (SELECT 'CERTIFICATE' t FROM dual
               UNION ALL SELECT 'PROVENANCE' FROM dual) d
   WHERE w.title NOT LIKE 'Untitled Composition %';
  check_rows('ARTWORK_DOCUMENTS', SQL%ROWCOUNT, v_works * 2);

  COMMIT;
END;
/

PROMPT
PROMPT OK. Dupa 04_audit_policies.sql si 04b_fga.sql, blocheaza contul owner
PROMPT (ruleaza ca SYSDBA, in ORCLPDB1):
PROMPT   ALTER USER vault_owner ACCOUNT LOCK;

EXIT
