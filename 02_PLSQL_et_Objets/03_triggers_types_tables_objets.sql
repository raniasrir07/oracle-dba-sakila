-- PROJET SAKILA - PARTIE 3 : TRIGGERS, TYPES OBJETS ET TABLES OBJETS
-- Réalisé par : Rania SRIR
-- Pour rejouer le script, exécuter d'abord la section Nettoyage commentée à la fin.
-- Les erreurs ORA-20001, ORA-20002 et ORA-20003 des tests sont attendues.

SET SERVEROUTPUT ON;

-- ---------------------------------------------------------------------------
-- ÉTAPE 0 : VÉRIFICATION DES PRIVILÈGES ET DE L'ENVIRONNEMENT
-- ---------------------------------------------------------------------------
SELECT * FROM SESSION_PRIVS;

SELECT TRIGGER_NAME, TABLE_NAME
FROM USER_TRIGGERS;

-- Vérifier notamment la présence des privilèges CREATE TRIGGER et CREATE TYPE.
-- Si ces privilèges manquent, l'administrateur doit accorder les droits au schéma SAKILA.

-- ---------------------------------------------------------------------------
-- ÉTAPE 1 : TRIGGERS SUR LES TABLES RELATIONNELLES SAKILA
-- ---------------------------------------------------------------------------

-- 1.1 Table de journalisation et séquence d'identifiants
CREATE TABLE AUDIT_SAKILA_LOG (
    id_log       NUMBER PRIMARY KEY,
    table_cible  VARCHAR2(30),
    operation    VARCHAR2(20),
    detail       VARCHAR2(200),
    utilisateur  VARCHAR2(30),
    date_action  DATE
);

CREATE SEQUENCE SEQ_AUDIT_SAKILA
    START WITH 1
    INCREMENT BY 1;

-- 1.2 Niveau instruction : BEFORE sur FILM
CREATE OR REPLACE TRIGGER TRG_FILM_BEFORE_ORDRE
    BEFORE INSERT OR UPDATE OF RENTAL_RATE
    ON FILM
BEGIN
    DBMS_OUTPUT.PUT_LINE(
        '1. [ORDRE BEFORE] Debut du traitement sur la table FILM.'
    );
END TRG_FILM_BEFORE_ORDRE;
/

-- 1.3 Niveau ligne : BEFORE sur FILM
-- Règles : tarif strictement positif, hausse maximale de 50 %, mise à jour de LAST_UPDATE.
CREATE OR REPLACE TRIGGER TRG_FILM_BEFORE_LIGNE
    BEFORE INSERT OR UPDATE OF RENTAL_RATE
    ON FILM
    FOR EACH ROW
BEGIN
    DBMS_OUTPUT.PUT_LINE(
        '2. [LIGNE BEFORE] Controle du film ID ' || :NEW.FILM_ID
    );

    -- Règle métier 1 : un tarif ne peut pas être nul ou négatif.
    IF :NEW.RENTAL_RATE <= 0 THEN
        RAISE_APPLICATION_ERROR(
            -20001,
            'Erreur metier : le tarif de location doit etre strictement positif.'
        );
    END IF;

    -- Règle métier 2 : une hausse supérieure à 50 % est interdite.
    IF UPDATING
       AND :NEW.RENTAL_RATE > (:OLD.RENTAL_RATE * 1.5) THEN
        RAISE_APPLICATION_ERROR(
            -20002,
            'Erreur metier : augmentation de tarif superieure a 50% interdite.'
        );
    END IF;

    -- Mise à jour automatique de la date de modification.
    :NEW.LAST_UPDATE := SYSDATE;
END TRG_FILM_BEFORE_LIGNE;
/

-- 1.4 Niveau ligne : AFTER sur FILM, journalisation des INSERT et UPDATE
CREATE OR REPLACE TRIGGER TRG_FILM_AFTER_LIGNE
    AFTER INSERT OR UPDATE OF RENTAL_RATE
    ON FILM
    FOR EACH ROW
BEGIN
    DBMS_OUTPUT.PUT_LINE(
        '3. [LIGNE AFTER] Journalisation dans AUDIT_SAKILA_LOG pour le film '
        || :NEW.TITLE
    );

    IF INSERTING THEN
        INSERT INTO AUDIT_SAKILA_LOG
        VALUES (
            SEQ_AUDIT_SAKILA.NEXTVAL,
            'FILM',
            'INSERT',
            'Nouveau film : ' || :NEW.TITLE || ' | Tarif = ' || :NEW.RENTAL_RATE,
            USER,
            SYSDATE
        );
    ELSIF UPDATING THEN
        INSERT INTO AUDIT_SAKILA_LOG
        VALUES (
            SEQ_AUDIT_SAKILA.NEXTVAL,
            'FILM',
            'UPDATE',
            'Film ID ' || :NEW.FILM_ID
                || ' | Ancien tarif = ' || :OLD.RENTAL_RATE
                || ' -> Nouveau = ' || :NEW.RENTAL_RATE,
            USER,
            SYSDATE
        );
    END IF;
END TRG_FILM_AFTER_LIGNE;
/

-- 1.5 Niveau instruction : AFTER sur FILM
CREATE OR REPLACE TRIGGER TRG_FILM_AFTER_ORDRE
    AFTER INSERT OR UPDATE OF RENTAL_RATE
    ON FILM
BEGIN
    DBMS_OUTPUT.PUT_LINE(
        '4. [ORDRE AFTER] Fin globale du traitement sur la table FILM.'
    );
END TRG_FILM_AFTER_ORDRE;
/

-- 1.6 Trigger multi-événements sur PAYMENT
-- La clause WHEN limite l'audit aux paiements dont le montant ancien ou nouveau > 5.
CREATE OR REPLACE TRIGGER TRG_PAYMENT_AUDIT
    AFTER INSERT OR UPDATE OR DELETE
    ON PAYMENT
    FOR EACH ROW
    WHEN (NEW.AMOUNT > 5 OR OLD.AMOUNT > 5)
BEGIN
    IF INSERTING THEN
        INSERT INTO AUDIT_SAKILA_LOG
        VALUES (
            SEQ_AUDIT_SAKILA.NEXTVAL,
            'PAYMENT',
            'INSERT',
            'Paiement important ID ' || :NEW.PAYMENT_ID
                || ' : ' || :NEW.AMOUNT || ' USD',
            USER,
            SYSDATE
        );
    ELSIF UPDATING THEN
        INSERT INTO AUDIT_SAKILA_LOG
        VALUES (
            SEQ_AUDIT_SAKILA.NEXTVAL,
            'PAYMENT',
            'UPDATE',
            'Modif paiement ID ' || :NEW.PAYMENT_ID
                || ' : ' || :OLD.AMOUNT || ' -> ' || :NEW.AMOUNT,
            USER,
            SYSDATE
        );
    ELSIF DELETING THEN
        INSERT INTO AUDIT_SAKILA_LOG
        VALUES (
            SEQ_AUDIT_SAKILA.NEXTVAL,
            'PAYMENT',
            'DELETE',
            'Suppression paiement ID ' || :OLD.PAYMENT_ID
                || ' (Montant : ' || :OLD.AMOUNT || ')',
            USER,
            SYSDATE
        );
    END IF;
END TRG_PAYMENT_AUDIT;
/

-- 1.7 Tests sur FILM (les erreurs des tests 2 et 3 sont attendues)
-- Test 1 : hausse valide de 20 % pour le film 1.
UPDATE FILM
SET RENTAL_RATE = RENTAL_RATE * 1.2
WHERE FILM_ID = 1;

-- Test 2 : tarif négatif, rejet attendu avec ORA-20001.
UPDATE FILM
SET RENTAL_RATE = -2
WHERE FILM_ID = 1;

-- Test 3 : hausse de 100 %, rejet attendu avec ORA-20002.
UPDATE FILM
SET RENTAL_RATE = RENTAL_RATE * 2
WHERE FILM_ID = 1;

-- Seule la modification valide doit apparaître dans l'audit.
SELECT *
FROM AUDIT_SAKILA_LOG;

-- Annuler le changement d'essai et sa ligne d'audit.
ROLLBACK;

-- Vérification de l'état des triggers relationnels créés.
SELECT TRIGGER_NAME, TRIGGER_TYPE, TRIGGERING_EVENT, TABLE_NAME, STATUS
FROM USER_TRIGGERS
WHERE TRIGGER_NAME LIKE 'TRG\_%' ESCAPE '\'
ORDER BY TRIGGER_NAME;

-- 1.8 TEST DU TRIGGER TRG_PAYMENT_AUDIT
-- L'augmentation de 10 USD fait dépasser le seuil de 5 USD.
UPDATE PAYMENT
SET AMOUNT = AMOUNT + 10
WHERE PAYMENT_ID = 1;

-- Vérifier l'événement UPDATE enregistré dans la table d'audit.
SELECT ID_LOG, TABLE_CIBLE, OPERATION, DETAIL, UTILISATEUR, DATE_ACTION
FROM AUDIT_SAKILA_LOG
WHERE TABLE_CIBLE = 'PAYMENT'
  AND OPERATION = 'UPDATE'
ORDER BY ID_LOG DESC;

-- Annuler la modification du paiement et la ligne d'audit.
ROLLBACK;

-- ---------------------------------------------------------------------------
-- ÉTAPE 2 : TYPES OBJETS ET TABLES OBJETS
-- ---------------------------------------------------------------------------

-- 2.1 Cycle de vie d'un type : création, redéfinition et dépendance
CREATE TYPE T_DEMO_DEP AS OBJECT (
    code NUMBER
);
/

CREATE OR REPLACE TYPE T_DEMO_DEP AS OBJECT (
    code    NUMBER,
    libelle VARCHAR2(30)
);
/

CREATE TYPE T_DEMO_ENFANT AS OBJECT (
    id  NUMBER,
    dep T_DEMO_DEP
);
/

-- Exemple de suppression simple : cette commande échouerait car le type enfant dépend du parent.
-- DROP TYPE T_DEMO_DEP;

-- Démonstration du DROP FORCE des types de test.
DROP TYPE T_DEMO_DEP FORCE;
DROP TYPE T_DEMO_ENFANT FORCE;

-- 2.2 Types objets du modèle
CREATE OR REPLACE TYPE T_ADRESSE_OBJ AS OBJECT (
    rue         VARCHAR2(100),
    quartier    VARCHAR2(50),
    ville       VARCHAR2(60),
    code_postal VARCHAR2(20)
);
/

CREATE OR REPLACE TYPE T_FILM_OBJ AS OBJECT (
    film_id        NUMBER,
    titre          VARCHAR2(128),
    tarif_location NUMBER(4,2),
    duree_location NUMBER(2)
);
/

CREATE OR REPLACE TYPE T_CLIENT_OBJ AS OBJECT (
    customer_id      NUMBER,
    nom              VARCHAR2(50),
    prenom           VARCHAR2(50),
    email            VARCHAR2(80),
    actif            CHAR(1),
    date_inscription DATE,
    adresse          T_ADRESSE_OBJ
);
/

CREATE OR REPLACE TYPE T_LOCATION_OBJ AS OBJECT (
    rental_id     NUMBER,
    date_location DATE,
    montant       NUMBER(5,2),
    client_ref    REF T_CLIENT_OBJ,
    film          T_FILM_OBJ
);
/

-- 2.3 Tables objets et contraintes
CREATE TABLE FILMS_OBJ OF T_FILM_OBJ (
    CONSTRAINT pk_films_obj PRIMARY KEY (film_id),
    titre NOT NULL,
    tarif_location DEFAULT 2.99
);

CREATE TABLE CLIENTS_OBJ OF T_CLIENT_OBJ (
    CONSTRAINT pk_clients_obj PRIMARY KEY (customer_id),
    nom NOT NULL,
    prenom NOT NULL,
    actif DEFAULT '1'
);

CREATE TABLE LOCATIONS_OBJ OF T_LOCATION_OBJ (
    CONSTRAINT pk_locations_obj PRIMARY KEY (rental_id),
    SCOPE FOR (client_ref) IS CLIENTS_OBJ
);

-- 2.4 Clients de démonstration
-- Insertion avec le constructeur principal T_CLIENT_OBJ et le constructeur imbriqué T_ADRESSE_OBJ.
INSERT INTO CLIENTS_OBJ
VALUES (
    T_CLIENT_OBJ(
        9001,
        'ALAMI',
        'Sara',
        'sara.alami@sakila.ma',
        '1',
        TO_DATE('05/12/2026', 'DD/MM/YYYY'),
        T_ADRESSE_OBJ('12 Avenue Mohammed V', 'Centre Ville', 'Kenitra', '14000')
    )
);

-- Insertion sans le constructeur principal, mais avec le constructeur de l'adresse imbriquée.
-- Ce client est inactif afin de tester le trigger de l'étape 3.
INSERT INTO CLIENTS_OBJ
VALUES (
    9002,
    'BENNANI',
    'Youssef',
    'youssef.b@sakila.ma',
    '0',
    TO_DATE('05/12/2026', 'DD/MM/YYYY'),
    T_ADRESSE_OBJ('45 Bd Narjiss', 'Narjiss', 'Fes', '30000')
);

-- Import des dix premiers clients relationnels, avec leurs adresses et leurs villes.
INSERT INTO CLIENTS_OBJ
SELECT T_CLIENT_OBJ(
           c.CUSTOMER_ID,
           c.LAST_NAME,
           c.FIRST_NAME,
           c.EMAIL,
           TRIM(TO_CHAR(c.ACTIVE)),
           c.CREATE_DATE,
           T_ADRESSE_OBJ(a.ADDRESS, a.DISTRICT, ci.CITY, a.POSTAL_CODE)
       )
FROM CUSTOMER c
JOIN ADDRESS a ON c.ADDRESS_ID = a.ADDRESS_ID
JOIN CITY ci ON a.CITY_ID = ci.CITY_ID
WHERE c.CUSTOMER_ID <= 10;

-- Import des dix premiers films relationnels.
INSERT INTO FILMS_OBJ
SELECT T_FILM_OBJ(FILM_ID, TITLE, RENTAL_RATE, RENTAL_DURATION)
FROM FILM
WHERE FILM_ID <= 10;

-- Première location objet : REF(c) référence le client et VALUE(f) récupère l'objet film.
INSERT INTO LOCATIONS_OBJ
SELECT T_LOCATION_OBJ(
           1,
           SYSDATE,
           f.tarif_location,
           REF(c),
           VALUE(f)
       )
FROM CLIENTS_OBJ c, FILMS_OBJ f
WHERE c.customer_id = 9001
  AND f.film_id = 1;

COMMIT;

-- 2.5 Affichage et navigation entre objets
SELECT customer_id, nom, prenom, email
FROM CLIENTS_OBJ;

-- Accès aux attributs de l'adresse imbriquée à l'aide de l'alias c.
SELECT c.nom,
       c.prenom,
       c.adresse.ville AS "Ville du client",
       c.adresse.code_postal AS "Code Postal"
FROM CLIENTS_OBJ c
WHERE c.adresse.ville = 'Kenitra';

-- Navigation de la location vers le client avec DEREF, et lecture du film intégré.
SELECT l.rental_id,
       l.date_location,
       DEREF(l.client_ref).nom AS client_nom,
       DEREF(l.client_ref).adresse.ville AS client_ville,
       l.film.titre AS titre_film,
       l.montant
FROM LOCATIONS_OBJ l;

-- Mise à jour simple de l'email du client ALAMI.
UPDATE CLIENTS_OBJ
SET email = 'sara.nouveau@sakila.ma'
WHERE nom = 'ALAMI';

-- Mise à jour des attributs de l'adresse imbriquée (alias requis pour cette mise à jour).
UPDATE CLIENTS_OBJ c
SET c.adresse.ville = 'Rabat',
    c.adresse.code_postal = '10000'
WHERE c.adresse.ville = 'Kenitra';

-- Vérification de l'adresse mise à jour, puis validation.
SELECT c.nom, c.adresse.ville, c.adresse.code_postal
FROM CLIENTS_OBJ c
WHERE c.customer_id = 9001;

COMMIT;

-- ---------------------------------------------------------------------------
-- ÉTAPE 3 : TRIGGER SUR LA TABLE OBJET LOCATIONS_OBJ
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER TRG_LOC_OBJ_CONTROLE
    BEFORE INSERT
    ON LOCATIONS_OBJ
    FOR EACH ROW
DECLARE
    v_client T_CLIENT_OBJ;
BEGIN
    IF :NEW.client_ref IS NOT NULL THEN
        -- Récupération de l'objet client pointé par le REF.
        SELECT DEREF(:NEW.client_ref)
        INTO v_client
        FROM DUAL;

        -- Refuser une location lorsque le client est inactif.
        IF v_client.actif = '0' THEN
            RAISE_APPLICATION_ERROR(
                -20003,
                'Location refusee : le client objet '
                    || v_client.nom || ' est inactif !'
            );
        END IF;

        DBMS_OUTPUT.PUT_LINE(
            'Location objet validee pour : ' || v_client.nom
                || ' | Film : ' || :NEW.film.titre
        );
    END IF;
END TRG_LOC_OBJ_CONTROLE;
/

-- Test 1 : location acceptée pour le client actif SMITH (customer_id 1), film 2.
INSERT INTO LOCATIONS_OBJ
SELECT T_LOCATION_OBJ(2, SYSDATE, f.tarif_location, REF(c), VALUE(f))
FROM CLIENTS_OBJ c, FILMS_OBJ f
WHERE c.customer_id = 1
  AND f.film_id = 2;

-- Test 2 : insertion refusée pour le client inactif BENNANI (customer_id 9002), ORA-20003 attendue.
INSERT INTO LOCATIONS_OBJ
SELECT T_LOCATION_OBJ(3, SYSDATE, f.tarif_location, REF(c), VALUE(f))
FROM CLIENTS_OBJ c, FILMS_OBJ f
WHERE c.customer_id = 9002
  AND f.film_id = 2;

COMMIT;

-- ---------------------------------------------------------------------------
-- VÉRIFICATION FINALE DES TRIGGERS PERSONNALISÉS
-- Le caractère _ est échappé afin de chercher littéralement le préfixe TRG_.
-- ---------------------------------------------------------------------------
SELECT TRIGGER_NAME, TRIGGER_TYPE, TRIGGERING_EVENT, TABLE_NAME, STATUS
FROM USER_TRIGGERS
WHERE TRIGGER_NAME LIKE 'TRG\_%' ESCAPE '\'
ORDER BY TRIGGER_NAME;

-- ============================================================================
-- NETTOYAGE (CLEANUP) - COMMANDES COMMENTÉES
-- Décommenter et exécuter cette section manuellement avant de rejouer le script.
-- Elle supprime uniquement les objets créés pour la Partie 3.
-- L'ordre respecte les dépendances entre triggers, tables, types et séquence.
-- ============================================================================
-- DROP TRIGGER TRG_LOC_OBJ_CONTROLE;
-- DROP TRIGGER TRG_PAYMENT_AUDIT;
-- DROP TRIGGER TRG_FILM_AFTER_ORDRE;
-- DROP TRIGGER TRG_FILM_AFTER_LIGNE;
-- DROP TRIGGER TRG_FILM_BEFORE_LIGNE;
-- DROP TRIGGER TRG_FILM_BEFORE_ORDRE;
--
-- DROP TABLE LOCATIONS_OBJ;
-- DROP TABLE CLIENTS_OBJ;
-- DROP TABLE FILMS_OBJ;
-- DROP TABLE AUDIT_SAKILA_LOG;
--
-- DROP SEQUENCE SEQ_AUDIT_SAKILA;
--
-- DROP TYPE T_DEMO_ENFANT FORCE;
-- DROP TYPE T_DEMO_DEP FORCE;
-- DROP TYPE T_LOCATION_OBJ FORCE;
-- DROP TYPE T_CLIENT_OBJ FORCE;
-- DROP TYPE T_FILM_OBJ FORCE;
-- DROP TYPE T_ADRESSE_OBJ FORCE;
-- ============================================================================
