# 🖼️ Partie 3 — Bases de Données Multimédias avec Oracle (Sakila)

Ce dossier regroupe les 4 sous-parties du module **Bases de données multimédias avec Oracle**, appliquées à la vidéothèque **Sakila** (avec les médias du film `1 - ACADEMY DINOSAUR` : `affiche_sakila.png` et `fiche_film.pdf`).

## Ordre d'exécution & avancement

1. ✅ **[01_types_multimedias_directory_bfile.sql](./01_types_multimedias_directory_bfile.sql)** *(Sophia YASSFOULI)* — Création de `MEDIA_DIR`, tables `FILM_MEDIAS_EXT` (`BFILE`) et `FILM_MEDIAS` (`BLOB`), vérification `USER_LOBS` (`SECUREFILE = YES`).
2. ✅ **[02_stockage_manipulation_blob.sql](./02_stockage_manipulation_blob.sql)** *(Rania SRIR)* — Procédure `CHARGER_MEDIA_FILM`, chargement PNG/PDF, 3 états (`CHARGÉ`/`NULL`/`VIDE`), signatures hexadécimales, test `ROLLBACK` et comparaison `BFILE` vs `BLOB`.
3. ⏳ **[03_modelisation_1N_vues_contraintes.sql](./03_modelisation_1N_vues_contraintes.sql)** *(À venir)* — Rattachement `1—N` vers `SAKILA.FILM`, vue `V_CATALOGUE_FILMS` et tests des contraintes `ORA-`.
4. ⏳ **[04_extraction_python_securite.sql](./04_extraction_python_securite.sql)** *(À venir)* — Extraction binaire `UTL_FILE`, script Python `oracledb` et sécurisation par rôles médias.
