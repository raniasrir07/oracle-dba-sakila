-- ============================================================
-- PROJET SAKILA - PARTIE 4 : LES COLLECTIONS
-- Hypothèses (à vérifier avec DESC) :
--   FILM(FILM_ID, TITLE, SPECIAL_FEATURES VARCHAR2 séparé par des virgules)
--   ACTOR(ACTOR_ID, FIRST_NAME, LAST_NAME)
--   FILM_ACTOR(ACTOR_ID, FILM_ID)
-- Exécuter connecté au schéma qui contient les tables Sakila.
-- ============================================================
SET SERVEROUTPUT ON
 
-- ============================================================
-- 1. VARRAY
-- ============================================================
 -- 1.1 Type VARRAY (4 valeurs max : Trailers, Commentaries,
--     Deleted Scenes, Behind the Scenes)
CREATE OR REPLACE TYPE T_FEATURES AS VARRAY(4) OF VARCHAR2(30);
/
 
-- 1.2 Table FILM_VA : copie de FILM avec SPECIAL_FEATURES en T_FEATURES
--     (la table FILM d'origine reste intacte)
CREATE TABLE FILM_VA AS
  SELECT FILM_ID, TITLE FROM FILM;
 
ALTER TABLE FILM_VA ADD (SPECIAL_FEATURES T_FEATURES);
 
-- Conversion de la chaîne 'A,B,C' en VARRAY
UPDATE FILM_VA v
SET v.SPECIAL_FEATURES = (
  SELECT CAST(MULTISET(
           SELECT TRIM(REGEXP_SUBSTR(f.SPECIAL_FEATURES, '[^,]+', 1, LEVEL))
           FROM DUAL
           CONNECT BY REGEXP_SUBSTR(f.SPECIAL_FEATURES, '[^,]+', 1, LEVEL) IS NOT NULL
         ) AS T_FEATURES)
  FROM FILM f
  WHERE f.FILM_ID = v.FILM_ID
);
COMMIT;
 
-- 1.3 Affichage avec TABLE()
SELECT v.FILM_ID, v.TITLE, t.COLUMN_VALUE AS FEATURE
FROM   FILM_VA v, TABLE(v.SPECIAL_FEATURES) t
WHERE  v.FILM_ID <= 5
ORDER  BY v.FILM_ID;
 
-- 1.4 Erreur ORA-22909 : 5 éléments dans un VARRAY(4)
UPDATE FILM_VA
SET    SPECIAL_FEATURES = T_FEATURES('Trailers','Commentaries','Deleted Scenes',
                                     'Behind the Scenes','Bonus')
WHERE  FILM_ID = 1;
-- => ORA-22909: exceeded maximum VARRAY limit
 
-- 1.5 Agrandir la limite (on ne peut qu'augmenter)
ALTER TYPE T_FEATURES MODIFY LIMIT 6 CASCADE;
 
-- Refaire l'UPDATE : cette fois ça passe
UPDATE FILM_VA
SET    SPECIAL_FEATURES = T_FEATURES('Trailers','Commentaries','Deleted Scenes',
                                     'Behind the Scenes','Bonus')
WHERE  FILM_ID = 1;
COMMIT;
 
SELECT t.COLUMN_VALUE AS FEATURE
FROM   FILM_VA v, TABLE(v.SPECIAL_FEATURES) t
WHERE  v.FILM_ID = 1;
 
-- ============================================================
-- 2. NESTED TABLE : FILM_CASTING
-- ============================================================
 
-- 2.1 Types
CREATE OR REPLACE TYPE T_ACTEUR AS OBJECT (
  ACTOR_ID   NUMBER,
  FIRST_NAME VARCHAR2(45),
  LAST_NAME  VARCHAR2(45)
);
/
CREATE OR REPLACE TYPE T_ACTEURS AS TABLE OF T_ACTEUR;
/
 
-- 2.2 Table avec table imbriquée
CREATE TABLE FILM_CASTING (
  FILM_ID NUMBER PRIMARY KEY,
  TITLE   VARCHAR2(255),
  CASTING T_ACTEURS
) NESTED TABLE CASTING STORE AS FILM_CASTING_NT;
 
-- 2.3 Remplissage depuis FILM, FILM_ACTOR et ACTOR
INSERT INTO FILM_CASTING
SELECT f.FILM_ID,
       f.TITLE,
       CAST(MULTISET(
              SELECT T_ACTEUR(a.ACTOR_ID, a.FIRST_NAME, a.LAST_NAME)
              FROM   FILM_ACTOR fa
              JOIN   ACTOR a ON a.ACTOR_ID = fa.ACTOR_ID
              WHERE  fa.FILM_ID = f.FILM_ID
            ) AS T_ACTEURS)
FROM   FILM f;
COMMIT;
 
-- Vérification
SELECT c.FILM_ID, c.TITLE, t.FIRST_NAME, t.LAST_NAME
FROM   FILM_CASTING c, TABLE(c.CASTING) t
WHERE  c.FILM_ID = 1;
 
-- 2.4 INSERT dans la collection d'un film
INSERT INTO TABLE(SELECT CASTING FROM FILM_CASTING WHERE FILM_ID = 1)
VALUES (T_ACTEUR(999, 'JOHN', 'DOE'));
 
-- 2.5 UPDATE d'un élément
UPDATE TABLE(SELECT CASTING FROM FILM_CASTING WHERE FILM_ID = 1) t
SET    t.FIRST_NAME = 'JANE'
WHERE  t.ACTOR_ID = 999;
 
SELECT t.* FROM TABLE(SELECT CASTING FROM FILM_CASTING WHERE FILM_ID = 1) t
WHERE  t.ACTOR_ID = 999;
 
-- 2.6 DELETE d'un élément
DELETE FROM TABLE(SELECT CASTING FROM FILM_CASTING WHERE FILM_ID = 1) t
WHERE  t.ACTOR_ID = 999;
COMMIT;
 
-- ============================================================
-- 3. COLLECTIONS EN PL/SQL
-- ============================================================
 
-- 3.1 Méthodes sur un VARRAY : COUNT, LIMIT, FIRST, LAST, EXTEND,
--     TRIM, DELETE, EXISTS + ajout et modification d'un élément
DECLARE
  v_feat T_FEATURES := T_FEATURES('Trailers', 'Commentaries');
 
  PROCEDURE afficher(p_titre VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- ' || p_titre);
    DBMS_OUTPUT.PUT_LINE('COUNT=' || v_feat.COUNT || '  LIMIT=' || v_feat.LIMIT ||
                         '  FIRST=' || NVL(TO_CHAR(v_feat.FIRST), 'null') ||
                         '  LAST='  || NVL(TO_CHAR(v_feat.LAST),  'null'));
    IF v_feat.COUNT > 0 THEN
      FOR i IN v_feat.FIRST .. v_feat.LAST LOOP
        DBMS_OUTPUT.PUT_LINE('   (' || i || ') ' || v_feat(i));
      END LOOP;
    END IF;
END;
BEGIN
  afficher('Départ');
 
  -- Ajouter un élément : EXTEND puis affectation
  v_feat.EXTEND;
  v_feat(3) := 'Deleted Scenes';
  afficher('Après EXTEND + ajout');
 
  -- Modifier un élément
  v_feat(2) := 'Commentaries (modifié)';
  afficher('Après modification de (2)');
 
  -- EXISTS
  IF v_feat.EXISTS(3)  THEN DBMS_OUTPUT.PUT_LINE('EXISTS(3)  = TRUE');  END IF;
  IF NOT v_feat.EXISTS(10) THEN DBMS_OUTPUT.PUT_LINE('EXISTS(10) = FALSE'); END IF;
 
  -- TRIM : enlève le dernier élément
  v_feat.TRIM;
  afficher('Après TRIM');
 
  -- DELETE : sur un VARRAY, seul DELETE sans argument est permis (vide tout)
  v_feat.DELETE;
  afficher('Après DELETE');
END;
/
 
-- 3.2 DELETE(i) et EXISTS sur une NESTED TABLE locale
--     (DELETE(i) n'est pas permis sur un VARRAY)
DECLARE
  TYPE t_nt IS TABLE OF VARCHAR2(30);
  v_nt t_nt := t_nt('A', 'B', 'C');
BEGIN
  v_nt.DELETE(2);
  DBMS_OUTPUT.PUT_LINE('COUNT=' || v_nt.COUNT || '  LAST=' || v_nt.LAST);
  IF NOT v_nt.EXISTS(2) THEN
    DBMS_OUTPUT.PUT_LINE('L''élément 2 n''existe plus (trou dans la collection)');
  END IF;
END;
/
 
-- 3.3 Erreur ORA-06532 : dépassement de la limite avec EXTEND
--     (version avec capture pour afficher le message)
DECLARE
  v_feat T_FEATURES := T_FEATURES('Trailers');
BEGIN
  FOR i IN 1 .. v_feat.LIMIT + 1 LOOP
    v_feat.EXTEND;
  END LOOP;
EXCEPTION
  WHEN SUBSCRIPT_OUTSIDE_LIMIT THEN
    DBMS_OUTPUT.PUT_LINE('Erreur : ' || SQLERRM);
END;
/
 
-- Version sans capture (pour la capture d'écran de l'erreur brute)
DECLARE
  v_feat T_FEATURES := T_FEATURES('Trailers');
BEGIN
  FOR i IN 1 .. v_feat.LIMIT + 1 LOOP
    v_feat.EXTEND;
  END LOOP;
END;
/
-- => ORA-06532: Subscript outside of limit
 
