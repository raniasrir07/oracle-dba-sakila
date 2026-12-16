-- =====================================================================
-- PARTIE 3 : Modélisation FILM 1-N FILM_MEDIAS, vue et contraintes
-- Connexion : SAKILA (XEPDB1)
-- =====================================================================

-- 1. Rattachement à ACADEMY DINOSAUR
ALTER TABLE film_medias ADD (film_id NUMBER);   -- nullable d'abord

UPDATE film_medias SET film_id = 1;
COMMIT;

-- film_id doit être rempli avant le NOT NULL (sinon ORA-02296)
ALTER TABLE film_medias MODIFY (film_id NOT NULL);

ALTER TABLE film_medias ADD CONSTRAINT fk_fmedias_film
    FOREIGN KEY (film_id) REFERENCES film(film_id);

-- 2. Évolution de la procédure (4e paramètre p_film_id)
CREATE OR REPLACE PROCEDURE charger_media_film (
    p_fichier   IN VARCHAR2,
    p_mime      IN VARCHAR2,
    p_categorie IN VARCHAR2,
    p_film_id   IN NUMBER DEFAULT 1
) AS
    v_src  BFILE := BFILENAME('MEDIA_DIR', p_fichier);
    v_dst  BLOB;
    v_doff INTEGER := 1;
    v_soff INTEGER := 1;
BEGIN
    INSERT INTO film_medias (nom_fichier, type_mime, categorie, contenu, film_id)
    VALUES (p_fichier, p_mime, p_categorie, EMPTY_BLOB(), p_film_id)
    RETURNING contenu INTO v_dst;

    DBMS_LOB.FILEOPEN(v_src, DBMS_LOB.FILE_READONLY);
    DBMS_LOB.LOADBLOBFROMFILE(v_dst, v_src, DBMS_LOB.LOBMAXSIZE, v_doff, v_soff);
    DBMS_LOB.FILECLOSE(v_src);
END;
/

SELECT object_name, status
FROM user_objects
WHERE object_name = 'CHARGER_MEDIA_FILM';

-- Test sur un 2e film (FILM_ID = 2, ACE GOLDFINGER)
EXEC charger_media_film('fiche_film.pdf', 'application/pdf', 'DOCUMENT', 2);
COMMIT;

-- 3. Vue catalogue (sans le BLOB) et synthèse
CREATE OR REPLACE VIEW v_catalogue_films AS
SELECT f.film_id, f.title AS titre, m.nom_fichier, m.type_mime, m.categorie,
       ROUND(DBMS_LOB.GETLENGTH(m.contenu)/1024, 1) AS taille_ko
FROM film f
JOIN film_medias m ON m.film_id = f.film_id;

SELECT * FROM v_catalogue_films ORDER BY film_id, nom_fichier;

SELECT titre, COUNT(*) AS nb_medias, SUM(taille_ko) AS total_ko
FROM v_catalogue_films
WHERE film_id = 1
GROUP BY titre;
-- Attendu : ACADEMY DINOSAUR | 4 | 5652,5
-- SUM ignore le NULL (extrait_a_venir.mp3) ; le BLOB vide compte pour 0.

-- 4. Tests d'intégrité (chacun doit échouer)
UPDATE film_medias SET film_id = 999999
WHERE nom_fichier = 'brouillon_affiche.png';        -- ORA-02291

DELETE FROM film WHERE film_id = 1;                 -- ORA-02292

UPDATE film_medias SET categorie = 'PHOTO'
WHERE nom_fichier = 'brouillon_affiche.png';        -- ORA-02290

INSERT INTO film_medias (nom_fichier, type_mime, categorie, film_id)
VALUES ('test.png', 'image/png', 'IMAGE', NULL);    -- ORA-01400
