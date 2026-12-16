# 🎬 Projet Oracle & Bases de Données — Base SAKILA (ENSA Kénitra · CI2)

Dépôt regroupant l'ensemble des travaux pratiques et projets réalisés en équipe de 4 étudiants sur la base **Sakila** sous **Oracle Database 21c XE** (`PDB : XEPDB1` · **Oracle SQL Developer**).

---

## 📁 Structure du dépôt (3 grandes parties)

```text
oracle-dba-sakila/
├── 01_DBA_Administration_Securite/       # Partie 1 : Administration & Sécurité Oracle (DBA)
├── 02_PLSQL_et_Objets/                   # Partie 2 : PL/SQL, Triggers, Types Objets & Collections
└── 03_Bases_Donnees_Multimedias/         # Partie 3 : Bases de données multimédias (BFILE, BLOB, Python)
```

---

## 🛡️ Partie 1 — Administration & Sécurité Oracle (`01_DBA_Administration_Securite/`)

| Sous-partie | Script | Notions abordées | Statut |
| :--- | :--- | :--- | :---: |
| **1.1** | [01_utilisateurs_quotas_profils.sql](./01_DBA_Administration_Securite/01_utilisateurs_quotas_profils.sql) | Tablespaces (`TBS_SAKILA_DATA`), création d'utilisateurs (`SAKILA_ADMIN`, `STAFF_MIKE`, `STAFF_JON`), quotas, profil `PROF_SAKILA` et erreurs `ORA-01045`, `ORA-01950`, `ORA-28000`, `ORA-28001` | ✅ |
| **1.2** | [02_privileges_objets_delegation.sql](./01_DBA_Administration_Securite/02_privileges_objets_delegation.sql) | Privilèges système/objet, granularité colonne (`EMAIL`, `ACTIVE`), `WITH GRANT OPTION` vs `WITH ADMIN OPTION` et révocation en cascade | ✅ |
| **1.3** | [03_roles_metiers_definer_rights.sql](./01_DBA_Administration_Securite/03_roles_metiers_definer_rights.sql) | Rôles métiers (`ROLE_AGENT_LOCATION`, `ROLE_MANAGER`, `ROLE_ADMIN_SAKILA`), `SESSION_ROLES`, et piège des vues (*Definer's Rights*) | ✅ |
| **1.4** | [04_synonymes_syscontext_audit.sql](./01_DBA_Administration_Securite/04_synonymes_syscontext_audit.sql) | Synonymes publics (16 tables Sakila), sécurité au niveau ligne (`V_MES_LOCATIONS` via `SYS_CONTEXT`) et audit global `UNION ALL` *(Rania SRIR)* | ✅ |

---

## ⚙️ Partie 2 — Ingénierie PL/SQL, Objets & Collections (`02_PLSQL_et_Objets/`)

| Sous-partie | Script | Notions abordées | Statut |
| :--- | :--- | :--- | :---: |
| **2.1** | [01_sql_avance_bases_plsql.sql](./02_PLSQL_et_Objets/01_sql_avance_bases_plsql.sql) | Requêtes SQL avancées, blocs anonymes et bases du PL/SQL | ✅ |
| **2.2** | [02_curseurs_fonctions_procedures_package.sql](./02_PLSQL_et_Objets/02_curseurs_fonctions_procedures_package.sql) | Curseurs explicites/paramétrés, fonctions, procédures et package de gestion *(Sophia YASSFOULI)* | ✅ |
| **2.3** | [03_triggers_types_tables_objets.sql](./02_PLSQL_et_Objets/03_triggers_types_tables_objets.sql) | Triggers (`FILM`, `PAYMENT`), table d'audit `AUDIT_SAKILA_LOG`, types objets, tables objets (`REF`/`DEREF`) et trigger sur table objet *(Rania SRIR)* | ✅ |
| **2.4** | [04_collections_varray_nested_table.sql](./02_PLSQL_et_Objets/04_collections_varray_nested_table.sql) | Collections Oracle (`VARRAY`, `NESTED TABLE`) et méthodes de collection PL/SQL | ✅ |

---

## 🖼️ Partie 3 — Bases de Données Multimédias (`03_Bases_Donnees_Multimedias/`)

> Voir les détails de coordination dans [03_Bases_Donnees_Multimedias/README.md](./03_Bases_Donnees_Multimedias/README.md).

| Sous-partie | Script | Notions abordées | Statut |
| :--- | :--- | :--- | :---: |
| **3.1** | [01_types_multimedias_directory_bfile.sql](./03_Bases_Donnees_Multimedias/01_types_multimedias_directory_bfile.sql) | Choix des types, `DIRECTORY MEDIA_DIR`, table `FILM_MEDIAS_EXT` (`BFILE`), `FILM_MEDIAS` (`BLOB` SecureFiles) et `USER_LOBS` *(Sophia YASSFOULI)* | ✅ |
| **3.2** | [02_stockage_manipulation_blob.sql](./03_Bases_Donnees_Multimedias/02_stockage_manipulation_blob.sql) | Procédure `CHARGER_MEDIA_FILM` (sans `COMMIT`), 3 états (`NULL`/`VIDE`/`CHARGÉ`), signatures hexadécimales, preuve `ROLLBACK` et test `BFILE` vs `BLOB` *(Rania SRIR)* | ✅ |
| **3.3** | [03_modelisation_1N_vues_contraintes.sql](./03_Bases_Donnees_Multimedias/03_modelisation_1N_vues_contraintes.sql) | Modélisation `FILM 1—N FILM_MEDIAS`, vue `V_CATALOGUE_FILMS`, statistiques `GROUP BY` et contraintes `ORA-02291`/`02292`/`02290`/`01400` | ⏳ À venir |
| **3.4** | [04_extraction_python_securite.sql](./03_Bases_Donnees_Multimedias/04_extraction_python_securite.sql) | Extraction binaire `UTL_FILE`, script Python (`oracledb`) et sécurisation par rôles (`ROLE_LECTEUR_MEDIA`, `ROLE_GESTION_MEDIA`) | ⏳ À venir |

---

## 🛠️ Environnement technique
- **SGBD :** Oracle Database 21c Express Edition (`oracle-xe` Docker / `XEPDB1`)
- **Outil :** Oracle SQL Developer
- **Schéma de travail :** `SAKILA` (et `SYSTEM` pour les opérations DBA)
