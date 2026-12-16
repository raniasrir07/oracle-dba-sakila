-- ====================================================================
-- MODULE       : Ingénierie & Administration des Bases de Données
-- PROJET       : Bases de données multimédias avec Oracle (Base SAKILA)
-- ÉTUDIANTE    : Rania SRIR (Génie Informatique CI2)
-- PARTIE 2     : Stockage et manipulation des BLOB SecureFiles
-- ENVIRONNEMENT: Oracle 21c XE (Docker : oracle-xe) / PDB : XEPDB1 / SQL Developer
-- MÉDIAS       : affiche_sakila.png (2 308 379 octets) & fiche_film.pdf (3 479 708 octets)
-- ====================================================================


-- ====================================================================
-- PRÉREQUIS DOCKER / POWERSHELL (à exécuter sur l'hôte avant le SQL)
-- ====================================================================
-- docker exec oracle-xe mkdir -p /opt/oracle/tp_media
-- docker cp affiche_sakila.png oracle-xe:/opt/oracle/tp_media/
-- docker cp fiche_film.pdf     oracle-xe:/opt/oracle/tp_media/
-- docker exec oracle-xe ls -l /opt/oracle/tp_media


-- ====================================================================
-- PARTIE 1 : CONFIGURATION DU DIRECTORY DANS LA PDB XEPDB1
-- Connexion : SYSTEM (C1_SYSTEM_XEPDB1)
-- ====================================================================

SELECT SYS_CONTEXT('USERENV', 'CON_NAME') FROM DUAL;
-- -> Résultat attendu : XEPDB1

CREATE OR REPLACE DIRECTORY MEDIA_DIR AS '/opt/oracle/tp_media';
GRANT READ, WRITE ON DIRECTORY MEDIA_DIR TO SAKILA;


-- ====================================================================
-- PARTIE 2 : CRÉATION DES TABLES MULTIMÉDIAS & INSPECTION SECUREFILES
-- Connexion : SAKILA (Sakila_XE)
-- ====================================================================

CREATE TABLE FILM_MEDIAS (
    id          NUMBER GENERATED ALWAYS AS IDENTITY,
    nom_fichier VARCHAR2(255) NOT NULL,
    type_mime   VARCHAR2(100) NOT NULL,
    categorie   VARCHAR2(20)  NOT NULL,
    contenu     BLOB,
    date_ajout  TIMESTAMP DEFAULT SYSTIMESTAMP,
    CONSTRAINT pk_film_medias PRIMARY KEY (id),
    CONSTRAINT ck_fmedias_categorie CHECK (categorie IN ('IMAGE','DOCUMENT','AUDIO','VIDEO'))
);

CREATE TABLE FILM_MEDIAS_EXT (
    id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nom     VARCHAR2(255) NOT NULL,
    fichier BFILE
);

INSERT INTO FILM_MEDIAS_EXT (nom, fichier)
VALUES ('affiche_sakila.png', BFILENAME('MEDIA_DIR', 'affiche_sakila.png'));
COMMIT;

-- Bloc PL/SQL de démonstration : EMPTY_BLOB(), RETURNING ... INTO, LOADBLOBFROMFILE
DECLARE
    v_src  BFILE := BFILENAME('MEDIA_DIR', 'affiche_sakila.png');
    v_dst  BLOB;
    v_doff INTEGER := 1;
    v_soff INTEGER := 1;
BEGIN
    INSERT INTO film_medias (nom_fichier, type_mime, categorie, contenu)
    VALUES ('affiche_sakila.png', 'image/png', 'IMAGE', EMPTY_BLOB())
    RETURNING contenu INTO v_dst;

    DBMS_LOB.FILEOPEN(v_src, DBMS_LOB.FILE_READONLY);
    DBMS_LOB.LOADBLOBFROMFILE(v_dst, v_src, DBMS_LOB.LOBMAXSIZE, v_doff, v_soff);
    DBMS_LOB.FILECLOSE(v_src);
    ROLLBACK;
END;
/

-- Vérification du segment LOB SecureFiles dans le dictionnaire de données
SELECT column_name, segment_name, securefile
FROM user_lobs
WHERE table_name = 'FILM_MEDIAS';
-- -> CONTENU | SYS_LOB0000077014C00005$$ | YES


-- ====================================================================
-- PARTIE 3 : PROCÉDURE RÉUTILISABLE CHARGER_MEDIA_FILM (SANS COMMIT)
-- Connexion : SAKILA (Sakila_XE)
-- ====================================================================

CREATE OR REPLACE PROCEDURE charger_media_film (
    p_fichier   IN VARCHAR2,
    p_mime      IN VARCHAR2,
    p_categorie IN VARCHAR2
) AS
    v_src  BFILE := BFILENAME('MEDIA_DIR', p_fichier);
    v_dst  BLOB;
    v_doff INTEGER := 1;
    v_soff INTEGER := 1;
BEGIN
    INSERT INTO film_medias (nom_fichier, type_mime, categorie, contenu)
    VALUES (p_fichier, p_mime, p_categorie, EMPTY_BLOB())
    RETURNING contenu INTO v_dst;

    DBMS_LOB.FILEOPEN(v_src, DBMS_LOB.FILE_READONLY);
    DBMS_LOB.LOADBLOBFROMFILE(v_dst, v_src, DBMS_LOB.LOBMAXSIZE, v_doff, v_soff);
    DBMS_LOB.FILECLOSE(v_src);
END;
/

-- Contrôle de compilation dans USER_OBJECTS
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'CHARGER_MEDIA_FILM';
-- -> CHARGER_MEDIA_FILM | PROCEDURE | VALID


-- ====================================================================
-- PARTIE 4 : CHARGEMENT DES MÉDIAS, 3 ÉTATS DU BLOB & SIGNATURES HEX
-- Connexion : SAKILA (Sakila_XE)
-- ====================================================================

EXEC charger_media_film('affiche_sakila.png', 'image/png', 'IMAGE');
EXEC charger_media_film('fiche_film.pdf', 'application/pdf', 'DOCUMENT');

INSERT INTO film_medias (nom_fichier, type_mime, categorie, contenu)
VALUES ('extrait_a_venir.mp3', 'audio/mpeg', 'AUDIO', NULL);

INSERT INTO film_medias (nom_fichier, type_mime, categorie, contenu)
VALUES ('brouillon_affiche.png', 'image/png', 'IMAGE', EMPTY_BLOB());

COMMIT;

-- Diagnostic des 3 états (CHARGÉ / NULL / VIDE), tailles et signatures (8 octets)
SELECT id,
       nom_fichier,
       CASE WHEN contenu IS NULL THEN 'NULL'
            WHEN DBMS_LOB.GETLENGTH(contenu) = 0 THEN 'VIDE'
            ELSE 'CHARGÉ' END                       AS etat,
       DBMS_LOB.GETLENGTH(contenu)                  AS octets,
       ROUND(DBMS_LOB.GETLENGTH(contenu) / 1024, 1) AS ko,
       RAWTOHEX(DBMS_LOB.SUBSTR(contenu, 8, 1))     AS signature
FROM film_medias
ORDER BY id;
-- -> ID=2 affiche_sakila.png   | CHARGÉ | 2308379 | 2254,3 | 89504E470D0A1A0A
-- -> ID=3 fiche_film.pdf       | CHARGÉ | 3479708 | 3398,2 | 255044462D312E34
-- -> ID=4 extrait_a_venir.mp3  | NULL   | (null)  | (null) | (null)
-- -> ID=5 brouillon_affiche.png| VIDE   | 0       | 0      | (null)


-- ====================================================================
-- PARTIE 5 : PREUVE TRANSACTIONNELLE PAR ROLLBACK
-- Connexion : SAKILA (Sakila_XE)
-- ====================================================================

SELECT COUNT(*) AS avant_test FROM film_medias;
-- -> 4

EXEC charger_media_film('affiche_sakila.png', 'image/png', 'IMAGE');
SELECT COUNT(*) AS apres_exec FROM film_medias;
-- -> 5

ROLLBACK;
SELECT COUNT(*) AS apres_rollback FROM film_medias;
-- -> 4


-- ====================================================================
-- PARTIE 6 : TEST COMPARATIF BFILE VS BLOB (DISPARITION DU FICHIER)
-- ====================================================================

-- Étape PowerShell : sortir temporairement affiche_sakila.png du répertoire
-- docker exec oracle-xe mv /opt/oracle/tp_media/affiche_sakila.png /tmp/
-- docker exec oracle-xe ls -l /opt/oracle/tp_media

-- 1. BFILE : FILEEXISTS renvoie 0 (fichier introuvable sur disque)
SELECT nom, DBMS_LOB.FILEEXISTS(fichier) AS existe
FROM film_medias_ext;
-- -> affiche_sakila.png | 0

-- 2. BFILE : GETLENGTH échoue avec ORA-22288 (No such file or directory)
SELECT DBMS_LOB.GETLENGTH(fichier) AS taille_bfile
FROM film_medias_ext;

-- 3. BLOB : la taille reste intacte en base (2 308 379 octets)
SELECT nom_fichier, DBMS_LOB.GETLENGTH(contenu) AS taille_blob
FROM film_medias
WHERE nom_fichier = 'affiche_sakila.png';
-- -> affiche_sakila.png | 2308379

-- Étape PowerShell : restaurer le fichier pour les parties suivantes
-- docker cp affiche_sakila.png oracle-xe:/opt/oracle/tp_media/
-- docker exec oracle-xe ls -l /opt/oracle/tp_media


-- =================================================================================
-- PARTIE 7 : NETTOYAGE (COMMENTÉ POUR CONSERVER LES OBJETS POUR LA PARTIE 3)
-- =================================================================================
/*
DROP PROCEDURE charger_media_film;
DELETE FROM film_medias;
COMMIT;
*/
