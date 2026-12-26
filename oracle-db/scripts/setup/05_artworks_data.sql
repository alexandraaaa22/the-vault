-- =============================================================================
-- The Vault | 05_artworks_data.sql
-- Cele 17 opere din artworks_data.txt, fiecare cu o licitatie deschisa.
-- Se ruleaza ca VAULT_OWNER, dupa 03_seed_data.sql. Doar adauga randuri; operele
-- care exista deja (acelasi titlu si artist) sunt sarite, deci se poate rula din nou.
--
--   docker cp scripts/setup/05_artworks_data.sql oracle-db:/tmp/
--   docker exec -it oracle-db sqlplus vault_owner@//localhost:1521/ORCLPDB1 @/tmp/05_artworks_data.sql
--
-- artwork_id este generat de Oracle, deci difera de cel din fisier. Anii "c." sunt
-- salvati fara "c.", pentru ca CREATION_YEAR este numeric.
-- =============================================================================

SET ECHO OFF
SET DEFINE OFF
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

INSERT INTO artworks (title, artist, creation_year, estimated_value, owner_id)
SELECT s.title, s.artist, s.creation_year, s.estimated_value, s.owner_id
  FROM (
  SELECT 1 n, 'Girl with a Pearl Earring' title, 'Johannes Vermeer' artist, 1665 creation_year, 40000000.00 estimated_value, 1 owner_id FROM dual UNION ALL
  SELECT 2 n, 'The Starry Night' title, 'Vincent van Gogh' artist, 1889 creation_year, 100000000.00 estimated_value, 2 owner_id FROM dual UNION ALL
  SELECT 3 n, 'The Persistence of Memory' title, 'Salvador Dali' artist, 1931 creation_year, 30000000.00 estimated_value, 2 owner_id FROM dual UNION ALL
  SELECT 4 n, 'The Kiss' title, 'Gustav Klimt' artist, 1908 creation_year, 75000000.00 estimated_value, 3 owner_id FROM dual UNION ALL
  SELECT 5 n, 'Guernica' title, 'Pablo Picasso' artist, 1937 creation_year, 120000000.00 estimated_value, 3 owner_id FROM dual UNION ALL
  SELECT 6 n, 'Water Lilies' title, 'Claude Monet' artist, 1906 creation_year, 45000000.00 estimated_value, 4 owner_id FROM dual UNION ALL
  SELECT 7 n, 'The Scream' title, 'Edvard Munch' artist, 1893 creation_year, 120000000.00 estimated_value, 4 owner_id FROM dual UNION ALL
  SELECT 8 n, 'Composition VIII' title, 'Wassily Kandinsky' artist, 1923 creation_year, 25000000.00 estimated_value, 5 owner_id FROM dual UNION ALL
  SELECT 9 n, 'American Gothic' title, 'Grant Wood' artist, 1930 creation_year, 12000000.00 estimated_value, 5 owner_id FROM dual UNION ALL
  SELECT 10 n, 'Impression, Sunrise' title, 'Claude Monet' artist, 1872 creation_year, 35000000.00 estimated_value, 6 owner_id FROM dual UNION ALL
  SELECT 11 n, 'The Birth of Venus' title, 'Sandro Botticelli' artist, 1485 creation_year, 90000000.00 estimated_value, 6 owner_id FROM dual UNION ALL
  SELECT 12 n, 'Campbell''s Soup Cans' title, 'Andy Warhol' artist, 1962 creation_year, 15000000.00 estimated_value, 1 owner_id FROM dual UNION ALL
  SELECT 13 n, 'Les Demoiselles d''Avignon' title, 'Pablo Picasso' artist, 1907 creation_year, 180000000.00 estimated_value, 2 owner_id FROM dual UNION ALL
  SELECT 14 n, 'The Night Watch' title, 'Rembrandt van Rijn' artist, 1642 creation_year, 70000000.00 estimated_value, 3 owner_id FROM dual UNION ALL
  SELECT 15 n, 'Nighthawks' title, 'Edward Hopper' artist, 1942 creation_year, 50000000.00 estimated_value, 4 owner_id FROM dual UNION ALL
  SELECT 16 n, 'Wanderer above the Sea of Fog' title, 'Caspar David Friedrich' artist, 1818 creation_year, 20000000.00 estimated_value, 5 owner_id FROM dual UNION ALL
  SELECT 17 n, 'The Great Wave off Kanagawa' title, 'Katsushika Hokusai' artist, 1831 creation_year, 22000000.00 estimated_value, 6 owner_id FROM dual
  ) s
 WHERE NOT EXISTS (SELECT 1 FROM artworks w
                    WHERE w.title = s.title AND w.artist = s.artist)
 ORDER BY s.n;

-- Pret de pornire = 30% din estimare; inchidere esalonata,
-- intre 15 si 31 de zile de la rulare. Eventualele opere "Untitled Composition" (date vechi) nu sunt atinse.
INSERT INTO auctions (artwork_id, start_price, start_time, end_time, status)
SELECT w.artwork_id,
       ROUND(w.estimated_value * 0.3, 2),
       SYSTIMESTAMP - INTERVAL '1' DAY,
       SYSTIMESTAMP + NUMTODSINTERVAL(14 + ROW_NUMBER() OVER (ORDER BY w.artwork_id), 'DAY'),
       'OPEN'
  FROM artworks w
 WHERE w.title NOT LIKE 'Untitled Composition %'
   AND NOT EXISTS (SELECT 1 FROM auctions a WHERE a.artwork_id = w.artwork_id);

COMMIT;

PROMPT
PROMPT OK. Urmeaza 06_artworks_activity.sql (tot ca VAULT_OWNER).

EXIT
