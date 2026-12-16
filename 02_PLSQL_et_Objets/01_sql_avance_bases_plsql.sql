-- Partie 1 : SQL avancé et bases du PL/SQL


SET SERVEROUTPUT ON;

-- =====================================================
-- 1.1 Préparation : nombre de lignes au départ
-- =====================================================
SELECT COUNT(*) AS nb_film_depart     FROM film;
SELECT COUNT(*) AS nb_rental_depart   FROM rental;
SELECT COUNT(*) AS nb_payment_depart  FROM payment;
SELECT COUNT(*) AS nb_category_depart FROM category;

-- =====================================================
-- 1.2.1 Top 10 des films les plus loués
-- =====================================================
SELECT *
FROM (
    SELECT f.film_id, f.title, COUNT(r.rental_id) AS nb_locations
    FROM film f
    JOIN inventory i ON i.film_id = f.film_id
    JOIN rental r    ON r.inventory_id = i.inventory_id
    GROUP BY f.film_id, f.title
    ORDER BY nb_locations DESC, f.title
)
WHERE ROWNUM <= 10;

-- =====================================================
-- 1.2.2 Chiffre d'affaires par catégorie
-- =====================================================
SELECT c.name AS categorie, SUM(p.amount) AS chiffre_affaires
FROM payment p
JOIN rental r         ON r.rental_id = p.rental_id
JOIN inventory i      ON i.inventory_id = r.inventory_id
JOIN film_category fc ON fc.film_id = i.film_id
JOIN category c       ON c.category_id = fc.category_id
GROUP BY c.name
ORDER BY chiffre_affaires DESC;

-- vérification : total de tous les paiements
SELECT SUM(amount) AS total_paiements FROM payment;

-- =====================================================
-- 1.2.3 Films jamais loués (NOT EXISTS)
-- =====================================================
SELECT f.film_id, f.title
FROM film f
WHERE NOT EXISTS (
    SELECT 1
    FROM inventory i
    JOIN rental r ON r.inventory_id = i.inventory_id
    WHERE i.film_id = f.film_id
)
ORDER BY f.title;

SELECT COUNT(*) AS nb_films_jamais_loues
FROM film f
WHERE NOT EXISTS (
    SELECT 1
    FROM inventory i
    JOIN rental r ON r.inventory_id = i.inventory_id
    WHERE i.film_id = f.film_id
);

-- =====================================================
-- 1.2.4 Acteurs ayant joué dans plus de 30 films (HAVING)
-- =====================================================
SELECT a.actor_id, a.first_name, a.last_name, COUNT(fa.film_id) AS nb_films
FROM actor a
JOIN film_actor fa ON fa.actor_id = a.actor_id
GROUP BY a.actor_id, a.first_name, a.last_name
HAVING COUNT(fa.film_id) > 30
ORDER BY nb_films DESC, a.last_name;

-- =====================================================
-- 1.2.5 Chiffre d'affaires par magasin et par mois
-- =====================================================
SELECT i.store_id,
       TO_CHAR(p.payment_date, 'YYYY-MM') AS mois,
       SUM(p.amount) AS chiffre_affaires
FROM payment p
JOIN rental r    ON r.rental_id = p.rental_id
JOIN inventory i ON i.inventory_id = r.inventory_id
GROUP BY i.store_id, TO_CHAR(p.payment_date, 'YYYY-MM')
ORDER BY i.store_id, mois;

-- =====================================================
-- 1.2.6 Locations rendues en retard
-- =====================================================
SELECT r.rental_id, f.title, r.rental_date, r.return_date,
       f.rental_duration AS jours_autorises,
       ROUND(r.return_date - r.rental_date, 1) AS jours_reels
FROM rental r
JOIN inventory i ON i.inventory_id = r.inventory_id
JOIN film f      ON f.film_id = i.film_id
WHERE r.return_date IS NOT NULL
  AND (r.return_date - r.rental_date) > f.rental_duration
ORDER BY jours_reels DESC, r.rental_id;

SELECT COUNT(*) AS nb_locations_en_retard
FROM rental r
JOIN inventory i ON i.inventory_id = r.inventory_id
JOIN film f      ON f.film_id = i.film_id
WHERE r.return_date IS NOT NULL
  AND (r.return_date - r.rental_date) > f.rental_duration;

-- =====================================================
-- 1.3.1 Variables %TYPE et %ROWTYPE
-- =====================================================
DECLARE
    v_film  film%ROWTYPE;
    v_titre film.title%TYPE;
BEGIN
    SELECT * INTO v_film FROM film WHERE film_id = 1;
    v_titre := v_film.title;

    DBMS_OUTPUT.PUT_LINE('Titre : ' || v_titre);
    DBMS_OUTPUT.PUT_LINE('Durée : ' || v_film.length || ' min');
    DBMS_OUTPUT.PUT_LINE('Classification : ' || v_film.rating);
    DBMS_OUTPUT.PUT_LINE('Prix de location : ' || TO_CHAR(v_film.rental_rate, 'FM0.00') || ' $');
END;
/

-- =====================================================
-- 1.3.2 SELECT INTO et exceptions
-- =====================================================
-- Cas 1 : NO_DATA_FOUND (film qui n'existe pas)
DECLARE
    v_film_id film.film_id%TYPE := 99999;
    v_titre   film.title%TYPE;
BEGIN
    SELECT title INTO v_titre FROM film WHERE film_id = v_film_id;
    DBMS_OUTPUT.PUT_LINE('Titre : ' || v_titre);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Aucun film avec le numéro ' || v_film_id);
END;
/

-- Cas 2 : TOO_MANY_ROWS (plusieurs films PG)
DECLARE
    v_titre film.title%TYPE;
BEGIN
    SELECT title INTO v_titre FROM film WHERE rating = 'PG';
    DBMS_OUTPUT.PUT_LINE('Titre : ' || v_titre);
EXCEPTION
    WHEN TOO_MANY_ROWS THEN
        DBMS_OUTPUT.PUT_LINE('Plusieurs films ont la classification PG : SELECT INTO ne lit qu''une seule ligne');
END;
/

-- vérification
SELECT COUNT(*) AS nb_films_pg FROM film WHERE rating = 'PG';

-- =====================================================
-- 1.3.3 IF / CASE : Bronze, Argent, Or
-- =====================================================
-- Seuils : Bronze < 100 $ ; Argent de 100 $ à moins de 130 $ ; Or à partir de 130 $

-- avec IF / ELSIF (un client)
DECLARE
    v_customer_id customer.customer_id%TYPE := 1;
    v_total       NUMBER;
    v_niveau      VARCHAR2(10);
BEGIN
    SELECT NVL(SUM(amount), 0) INTO v_total
    FROM payment
    WHERE customer_id = v_customer_id;

    IF v_total >= 130 THEN
        v_niveau := 'Or';
    ELSIF v_total >= 100 THEN
        v_niveau := 'Argent';
    ELSE
        v_niveau := 'Bronze';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Client ' || v_customer_id || ' : total ' || v_total || ' $ -> ' || v_niveau);
END;
/

-- avec CASE (clients 1 à 5)
DECLARE
    v_total  NUMBER;
    v_niveau VARCHAR2(10);
BEGIN
    FOR c IN (SELECT customer_id, first_name, last_name
              FROM customer
              WHERE customer_id <= 5
              ORDER BY customer_id) LOOP

        SELECT NVL(SUM(amount), 0) INTO v_total
        FROM payment
        WHERE customer_id = c.customer_id;

        v_niveau := CASE
                        WHEN v_total >= 130 THEN 'Or'
                        WHEN v_total >= 100 THEN 'Argent'
                        ELSE 'Bronze'
                    END;

        DBMS_OUTPUT.PUT_LINE(c.customer_id || ' ' || c.first_name || ' ' || c.last_name
                             || ' : ' || v_total || ' $ -> ' || v_niveau);
    END LOOP;
END;
/

-- vérification : nombre de clients par niveau
SELECT niveau, COUNT(*) AS nb_clients
FROM (
    SELECT c.customer_id,
           CASE
               WHEN SUM(NVL(p.amount, 0)) >= 130 THEN 'Or'
               WHEN SUM(NVL(p.amount, 0)) >= 100 THEN 'Argent'
               ELSE 'Bronze'
           END AS niveau
    FROM customer c
    LEFT JOIN payment p ON p.customer_id = c.customer_id
    GROUP BY c.customer_id
)
GROUP BY niveau
ORDER BY niveau;

-- =====================================================
-- 1.3.4 Les boucles : nombre de locations par mois
-- =====================================================
-- Boucle LOOP : mois 5 à 8 de 2005
DECLARE
    v_mois NUMBER := 5;
    v_nb   NUMBER;
BEGIN
    LOOP
        SELECT COUNT(*) INTO v_nb
        FROM rental
        WHERE EXTRACT(YEAR FROM rental_date) = 2005
          AND EXTRACT(MONTH FROM rental_date) = v_mois;

        DBMS_OUTPUT.PUT_LINE('Mois ' || v_mois || ' : ' || v_nb || ' locations');

        v_mois := v_mois + 1;
        EXIT WHEN v_mois > 8;
    END LOOP;
END;
/

-- Boucle WHILE : cumul des locations de mai à août 2005
DECLARE
    v_mois  NUMBER := 5;
    v_nb    NUMBER;
    v_cumul NUMBER := 0;
BEGIN
    WHILE v_mois <= 8 LOOP
        SELECT COUNT(*) INTO v_nb
        FROM rental
        WHERE EXTRACT(YEAR FROM rental_date) = 2005
          AND EXTRACT(MONTH FROM rental_date) = v_mois;

        v_cumul := v_cumul + v_nb;
        DBMS_OUTPUT.PUT_LINE('Mois ' || v_mois || ' : ' || v_nb || ' locations (cumul : ' || v_cumul || ')');

        v_mois := v_mois + 1;
    END LOOP;
END;
/

-- Boucle FOR : les 12 mois de 2005
DECLARE
    v_nb    NUMBER;
    v_total NUMBER := 0;
BEGIN
    FOR m IN 1..12 LOOP
        SELECT COUNT(*) INTO v_nb
        FROM rental
        WHERE EXTRACT(YEAR FROM rental_date) = 2005
          AND EXTRACT(MONTH FROM rental_date) = m;

        v_total := v_total + v_nb;
        IF v_nb > 0 THEN
            DBMS_OUTPUT.PUT_LINE('Mois ' || m || ' : ' || v_nb || ' locations');
        END IF;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Total 2005 : ' || v_total || ' locations');
END;
/

-- vérification
SELECT EXTRACT(MONTH FROM rental_date) AS mois, COUNT(*) AS nb_locations
FROM rental
WHERE EXTRACT(YEAR FROM rental_date) = 2005
GROUP BY EXTRACT(MONTH FROM rental_date)
ORDER BY mois;

-- =====================================================
-- 1.3.5 INSERT suivi d'un COMMIT
-- =====================================================
DECLARE
    v_id category.category_id%TYPE;
BEGIN
    INSERT INTO category (category_id, name, last_update)
    VALUES ((SELECT MAX(category_id) + 1 FROM category), 'Test Partie 1', SYSDATE)
    RETURNING category_id INTO v_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Catégorie ' || v_id || ' enregistrée et validée (COMMIT)');
END;
/

-- vérification : la ligne est bien dans la table
SELECT category_id, name, last_update FROM category WHERE name = 'Test Partie 1';
SELECT COUNT(*) AS nb_category_apres_insert FROM category;

-- nettoyage : je supprime la ligne de test
DELETE FROM category WHERE name = 'Test Partie 1';
COMMIT;

-- =====================================================
-- 1.4 Vérifications finales
-- =====================================================
SELECT COUNT(*) AS nb_film_fin     FROM film;
SELECT COUNT(*) AS nb_rental_fin   FROM rental;
SELECT COUNT(*) AS nb_payment_fin  FROM payment;
SELECT COUNT(*) AS nb_category_fin FROM category;
SELECT COUNT(*) AS nb_lignes_test  FROM category WHERE name = 'Test Partie 1';
