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
            id = id_out.getvalue()[0]
            conn.commit()
            print(f"Insere : ID={nouvel}, FILM_ID={film_id}, {taille_source} octets")

            # --- Relecture : lob.read() lit tout le BLOB
            cur.execute("SELECT contenu FROM film_medias WHERE id = :id",
                        id=nouvel)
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
