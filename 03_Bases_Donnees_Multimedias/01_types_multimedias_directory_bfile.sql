-- Bases de données multimédias - Tâche 1 - Sophia YASSFOULI


-- 1. dossier des fichiers et nom du conteneur (PowerShell)

-- cd "$HOME\Downloads\sakila"
-- dir
-- docker ps


-- 2. copier les fichiers dans le conteneur (PowerShell)

-- docker exec oracle-xe mkdir -p /opt/oracle/tp_media
-- docker cp affiche_sakila.png oracle-xe:/opt/oracle/tp_media/
-- docker cp fiche_film.pdf oracle-xe:/opt/oracle/tp_media/
-- docker exec oracle-xe ls -l /opt/oracle/tp_media


-- 3. vérifier le compte et le conteneur (sakila)

SELECT USER AS compte, SYS_CONTEXT('USERENV','CON_NAME') AS conteneur FROM dual;


-- 4. créer le directory et donner les droits (SYSTEM)

SHOW USER
ALTER SESSION SET CONTAINER = XEPDB1;
SELECT SYS_CONTEXT('USERENV','CON_NAME') AS conteneur FROM dual;

GRANT CREATE TABLE, CREATE SEQUENCE TO sakila;

CREATE OR REPLACE DIRECTORY media_dir
AS '/opt/oracle/tp_media';

GRANT READ, WRITE ON DIRECTORY media_dir TO sakila;


-- 5. vérifier le directory et les droits (SYSTEM)

SELECT directory_name, directory_path
FROM   all_directories
WHERE  directory_name = 'MEDIA_DIR';

SELECT grantee, table_name, privilege
FROM   dba_tab_privs
WHERE  table_name = 'MEDIA_DIR' AND grantee = 'SAKILA';


-- 6. créer la table des médias externes (sakila)

CREATE TABLE FILM_MEDIAS_EXT (
    id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nom     VARCHAR2(255) NOT NULL,
    fichier BFILE
);


-- 7. insérer les deux médias (sakila)

INSERT INTO FILM_MEDIAS_EXT (nom, fichier)
VALUES ('affiche_sakila.png', BFILENAME('MEDIA_DIR', 'affiche_sakila.png'));

INSERT INTO FILM_MEDIAS_EXT (nom, fichier)
VALUES ('fiche_film.pdf', BFILENAME('MEDIA_DIR', 'fiche_film.pdf'));

COMMIT;


-- 8. vérifier que les fichiers existent et leur taille (sakila)

SELECT id, nom,
       DBMS_LOB.FILEEXISTS(fichier) AS existe,
       DBMS_LOB.GETLENGTH(fichier)  AS octets
FROM   FILM_MEDIAS_EXT
ORDER  BY id;


-- 9. créer la table des médias BLOB (sakila)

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

DESC FILM_MEDIAS

SELECT COUNT(*) AS nb_medias FROM FILM_MEDIAS;


-- 10. vérifier le securefile (sakila)

SELECT table_name, column_name, segment_name, securefile
FROM   user_lobs
WHERE  table_name IN ('FILM_MEDIAS', 'FILM_MEDIAS_EXT');


-- 11. afficher les colonnes BLOB, CLOB et BFILE (sakila)

SELECT table_name, column_name, data_type
FROM   user_tab_columns
WHERE  data_type IN ('BLOB', 'CLOB', 'BFILE')
ORDER  BY table_name;


-- 12. tester un fichier absent (sakila)

SELECT 'C:\photos\film_absent.mp4' AS chemin_varchar2,
       DBMS_LOB.FILEEXISTS(BFILENAME('MEDIA_DIR', 'film_absent.mp4')) AS bfile_existe
FROM   dual;


-- 13. tester le directory en minuscules, erreur ORA-22285 voulue (sakila)

SELECT DBMS_LOB.FILEEXISTS(BFILENAME('media_dir', 'affiche_sakila.png')) AS existe
FROM   dual;
