-- ====================================================================
-- PROJET SAKILA : Bases de données multimédias avec Oracle
-- SOUS-PARTIE 4 : Extraction UTL_FILE, Python oracledb & Sécurité Médias
-- STATUT        : [EN ATTENTE DE DÉPÔT]
-- ====================================================================
-- Ce fichier sera complété prochainement avec :
--   1. Procédure EXTRAIRE_MEDIA_FILM(p_id, p_fichier) via UTL_FILE et DBMS_LOB.READ.
--   2. Script Python (python-oracledb) : insertion binaire et relecture depuis Oracle.
--   3. Rôles ROLE_LECTEUR_MEDIA / ROLE_GESTION_MEDIA, accès via V_CATALOGUE_FILMS
--      et CHARGER_MEDIA_FILM (sans accès direct à FILM_MEDIAS : ORA-00942, PLS-00201).


-- ====================================================================
-- PARTIE 1 : EXTRACTION BINAIRE PAR PAQUETS DE 32 767 OCTETS (UTL_FILE)
-- ====================================================================
-- Connexion : SAKILA (Sakila_XE)
-- 1) Procedure d'extraction
CREATE OR REPLACE PROCEDURE EXTRAIRE_MEDIA_FILM (
    p_id      IN NUMBER,          -- ID (2 = affiche, 3 = fiche PDF)
    p_fichier IN VARCHAR2         -- nom du fichier cree dans MEDIA_DIR
) IS
    c_taille_paquet CONSTANT PLS_INTEGER := 32767;
    v_blob   BLOB;
    v_total  INTEGER;
    v_pos    INTEGER := 1;
    v_nb     PLS_INTEGER;
    v_buf    RAW(32767);
    v_out    UTL_FILE.FILE_TYPE;
BEGIN
    SELECT contenu INTO v_blob
      FROM film_medias
     WHERE id = p_id;

    v_total := DBMS_LOB.GETLENGTH(v_blob);

    -- 'wb' = ecriture binaire ; 32767 = taille max de ligne/tampon
    v_out := UTL_FILE.FOPEN('MEDIA_DIR', p_fichier, 'wb', 32767);

    WHILE v_pos <= v_total LOOP
        v_nb := LEAST(c_taille_paquet, v_total - v_pos + 1);
        DBMS_LOB.READ(v_blob, v_nb, v_pos, v_buf);
        UTL_FILE.PUT_RAW(v_out, UTL_RAW.SUBSTR(v_buf, 1, v_nb), TRUE);
        v_pos := v_pos + v_nb;
    END LOOP;

    UTL_FILE.FCLOSE(v_out);
    DBMS_OUTPUT.PUT_LINE(p_fichier || ' : ' || v_total || ' octets ecrits');
EXCEPTION
    WHEN OTHERS THEN
        IF UTL_FILE.IS_OPEN(v_out) THEN
            UTL_FILE.FCLOSE(v_out);
        END IF;
        RAISE;
END EXTRAIRE_MEDIA_FILM;
/

-- 2) Execution
SET SERVEROUTPUT ON
BEGIN
    EXTRAIRE_MEDIA_FILM(2, 'copie_affiche_sakila.png');
    EXTRAIRE_MEDIA_FILM(3, 'copie_fiche_film.pdf');
END;
/

-- 3) Verification de la taille sur disque (cote Oracle)
DECLARE
    v_existe BOOLEAN; v_taille NUMBER; v_bs NUMBER;
    PROCEDURE verifier(p_nom VARCHAR2, p_attendu NUMBER) IS
    BEGIN
        UTL_FILE.FGETATTR('MEDIA_DIR', p_nom, v_existe, v_taille, v_bs);
        DBMS_OUTPUT.PUT_LINE(p_nom || ' : ' || v_taille || ' octets -> ' ||
            CASE WHEN v_taille = p_attendu THEN 'OK' ELSE 'ECART' END);
    END;
BEGIN
    verifier('copie_affiche_sakila.png', 2308379);
    verifier('copie_fiche_film.pdf',     3479708);
END;
/


-- Verification cote Docker (PowerShell) :
--   docker exec oracle-xe ls -l /opt/oracle/tp_media
--   docker cp oracle-xe:/opt/oracle/tp_media/copie_affiche_sakila.png .
--   Get-FileHash affiche_sakila.png, copie_affiche_sakila.png   # memes SHA256

-- Verification cote Docker (PowerShell) :
--   docker exec oracle-xe ls -l /opt/oracle/tp_media
--   docker cp oracle-xe:/opt/oracle/tp_media/copie_affiche_sakila.png .
--   Get-FileHash affiche_sakila.png, copie_affiche_sakila.png   # memes SHA256


-- ====================================================================
-- PARTIE 2 : SCRIPT PYTHON sakila_media.py (python-oracledb)
-- Fichier separe a enregistrer sous le nom sakila_media.py.
-- Installation : pip install oracledb
-- Execution    : python sakila_media.py affiche_sakila.png 1
--                python sakila_media.py fiche_film.pdf 2
-- ====================================================================
/*
#!/usr/bin/env python3
"""
sakila_media.py - Insertion puis relecture d'un media (BLOB) avec python-oracledb.
Usage : python sakila_media.py [affiche_sakila.png|fiche_film.pdf] [film_id]
Variables d'environnement : ORA_USER, ORA_PASSWORD, ORA_DSN (ex: localhost:1521/XEPDB1)
Hypothese : FILM_MEDIAS(ID, FILM_ID, NOM_FICHIER, TYPE_MIME, CATEGORIE, CONTENU BLOB)
"""
import mimetypes
import os
import sys
from getpass import getpass
from pathlib import Path

import oracledb


def main() -> int:
    source = Path(sys.argv[1] if len(sys.argv) > 1 else "affiche_sakila.png")
    film_id = int(sys.argv[2]) if len(sys.argv) > 2 else 1
    sortie = source.with_name(f"relu_{source.name}")

    if not source.is_file():
        print(f"Fichier introuvable : {source}")
        return 1

    donnees = source.read_bytes()
    taille_source = len(donnees)
    # CHECK ck_fmedias_categorie : IMAGE, DOCUMENT, AUDIO ou VIDEO
    categorie = os.environ.get("MEDIA_CATEGORIE", "IMAGE" if source.suffix == ".png" else "DOCUMENT")
    type_mime = mimetypes.guess_type(source.name)[0] or "application/octet-stream"

    user = os.environ.get("ORA_USER", "sakila")
    dsn = os.environ.get("ORA_DSN", "localhost:1521/XEPDB1")
    mdp = os.environ.get("ORA_PASSWORD") or getpass("Mot de passe Oracle : ")

    with oracledb.connect(user=user, password=mdp, dsn=dsn) as conn:
        with conn.cursor() as cur:
            # --- Insertion : variables liees uniquement (pas de concatenation SQL)
            cur.setinputsizes(contenu=oracledb.DB_TYPE_BLOB)
            id_out = cur.var(int)
            cur.execute(
                """
                INSERT INTO film_medias (film_id, nom_fichier, type_mime, categorie, contenu)
                VALUES (:film_id, :nom, :mime, :categorie, :contenu)
                RETURNING id INTO :nouvel_id
                """,
                film_id=film_id,
                nom=source.name,
                mime=type_mime,
                categorie=categorie,
                contenu=donnees,
                nouvel_id=id_out,
            )
            nouvel_id = id_out.getvalue()[0]
            conn.commit()
            print(f"Insere : ID={nouvel_id}, FILM_ID={film_id}, {taille_source} octets")

            # --- Relecture : lob.read() lit tout le BLOB
            cur.execute("SELECT contenu FROM film_medias WHERE id = :id", id=nouvel_id)
            lob = cur.fetchone()[0]
            relu = lob.read()
            sortie.write_bytes(relu)

    taille_relue = sortie.stat().st_size
    print(f"Source : {taille_source} octets | Relu : {taille_relue} octets")
    if taille_source == taille_relue and donnees == relu:
        print("OK : identique octet pour octet")
        return 0
    print("ERREUR : tailles ou contenus differents")
    return 2


if __name__ == "__main__":
    sys.exit(main())
*/


-- ====================================================================
-- PARTIE 3 : SECURISATION PAR ROLES (MOINDRE PRIVILEGE)
-- ====================================================================
-- ===== 1) En SYS / DBA (conteneur XEPDB1) ===========================
ALTER SESSION SET CONTAINER = XEPDB1;

-- Créer les rôles uniquement s'ils n'existent pas encore :
-- CREATE ROLE ROLE_LECTEUR_MEDIA;
-- CREATE ROLE ROLE_GESTION_MEDIA;

CREATE USER LECTEUR2 IDENTIFIED BY "ASMA" QUOTA 0 ON USERS;
CREATE USER GESTION2 IDENTIFIED BY "ASMA" QUOTA 0 ON USERS;
GRANT CREATE SESSION TO LECTEUR2, GESTION2;   -- seul privilege systeme

GRANT ROLE_LECTEUR_MEDIA TO LECTEUR2;
GRANT ROLE_GESTION_MEDIA TO GESTION2;

-- ===== 2) En SAKILA (proprietaire) : droits sur objets ==============
-- (Si deja accordes aux roles, ces commandes restent idempotentes)
GRANT SELECT  ON V_CATALOGUE_FILMS   TO ROLE_LECTEUR_MEDIA;
GRANT SELECT  ON V_CATALOGUE_FILMS   TO ROLE_GESTION_MEDIA;
GRANT EXECUTE ON CHARGER_MEDIA_FILM  TO ROLE_GESTION_MEDIA;
-- AUCUN GRANT sur FILM_MEDIAS : acces uniquement via la procedure.

-- ===== 3) Controle : zero acces direct a FILM_MEDIAS ================
-- (en DBA)
SELECT grantee, table_name, privilege
  FROM dba_tab_privs
 WHERE owner = 'SAKILA'
   AND grantee IN ('ROLE_LECTEUR_MEDIA','ROLE_GESTION_MEDIA','LECTEUR2','GESTION2')
 ORDER BY grantee, table_name;
-- Attendu : 3 lignes (uniquement sur les roles), aucune sur FILM_MEDIAS.

-- ===== 4) Preuves ===================================================
-- ---- Connecte en LECTEUR2 ----
SELECT COUNT(*) FROM SAKILA.V_CATALOGUE_FILMS;          -- OK
SELECT COUNT(*) FROM SAKILA.FILM_MEDIAS;                -- ORA-00942: table or view does not exist
BEGIN SAKILA.CHARGER_MEDIA_FILM('affiche_sakila.png','image/png','IMAGE',1); END;  -- PLS-00201: identifier 'SAKILA.CHARGER_MEDIA_FILM' must be declared
/

-- ---- Connecte en GESTION2 ----
SELECT COUNT(*) FROM SAKILA.V_CATALOGUE_FILMS;          -- OK
BEGIN SAKILA.CHARGER_MEDIA_FILM('affiche_sakila.png','image/png','IMAGE',1); END;  -- OK
/
ROLLBACK;   -- la procedure ne fait pas de COMMIT : on annule le doublon de test
DELETE FROM SAKILA.FILM_MEDIAS WHERE id = 1;            -- ORA-00942: table or view does not exist

-- ===== 5) Nettoyage eventuel (DBA) ==================================
-- DROP USER LECTEUR2 CASCADE;
-- DROP USER GESTION2 CASCADE;
-- (Ne supprimer les roles que si LECTEUR1 et GESTION1 ont aussi ete supprimes)
-- DROP ROLE ROLE_LECTEUR_MEDIA;
-- DROP ROLE ROLE_GESTION_MEDIA;
-- DROP ROLE ROLE_LECTEUR_MEDIA; DROP ROLE ROLE_GESTION_MEDIA;
