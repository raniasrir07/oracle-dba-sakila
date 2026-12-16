-- Partie 2 : curseurs, fonctions, procédures et package
-- Sophia YASSFOULI

SET SERVEROUTPUT ON;


-- 0. Avant de commencer

SELECT sequence_name FROM user_sequences;

SELECT trigger_name, table_name, status FROM user_triggers;

-- nombre de lignes au départ
SELECT COUNT(*) AS nb_rental_depart FROM rental;
SELECT COUNT(*) AS nb_payment_depart FROM payment;

-- copie de sécurité
CREATE TABLE rental_sauv AS SELECT * FROM rental;
CREATE TABLE payment_sauv AS SELECT * FROM payment;


-- 1. Curseur explicite : 

DECLARE
    v_customer_id payment.customer_id%TYPE := 1;
    v_amount      payment.amount%TYPE;
    v_total       NUMBER := 0;
    v_nb          NUMBER := 0;

    CURSOR c_paiements IS
        SELECT amount FROM payment WHERE customer_id = v_customer_id;
BEGIN
    IF NOT c_paiements%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Avant OPEN : le curseur est fermé');
    END IF;

    OPEN c_paiements;

    IF c_paiements%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Après OPEN : le curseur est ouvert');
    END IF;

    LOOP
        FETCH c_paiements INTO v_amount;
        EXIT WHEN c_paiements%NOTFOUND;
        IF v_amount IS NOT NULL THEN
            v_total := v_total + v_amount;
            v_nb := v_nb + 1;
        END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Nombre de lignes lues : ' || c_paiements%ROWCOUNT);

    CLOSE c_paiements;

    IF v_nb > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Total payé : ' || v_total);
        DBMS_OUTPUT.PUT_LINE('Nombre de paiements : ' || v_nb);
        DBMS_OUTPUT.PUT_LINE('Moyenne : ' || v_total / v_nb);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Ce client n''a aucun paiement');
    END IF;
END;
/

SELECT COUNT(*), SUM(amount), AVG(amount) FROM payment WHERE customer_id = 1;


-- Curseur avec WHILE :

DECLARE
    v_customer_id payment.customer_id%TYPE := 2;
    v_amount      payment.amount%TYPE;
    v_max         payment.amount%TYPE := 0;

    CURSOR c_paiements IS
        SELECT amount FROM payment WHERE customer_id = v_customer_id;
BEGIN
    OPEN c_paiements;
    FETCH c_paiements INTO v_amount;

    WHILE c_paiements%FOUND LOOP
        IF v_amount > v_max THEN
            v_max := v_amount;
        END IF;
        FETCH c_paiements INTO v_amount;
    END LOOP;

    CLOSE c_paiements;

    DBMS_OUTPUT.PUT_LINE('Plus gros paiement du client ' || v_customer_id || ' : ' || v_max);
END;
/

SELECT MAX(amount) FROM payment WHERE customer_id = 2;


-- 2. Boucle FOR sur un curseur

DECLARE
    v_categorie category.name%TYPE := 'Action';
    v_nb        NUMBER := 0;

    CURSOR c_films IS
        SELECT f.title, f.length, f.rental_rate
        FROM film f
        JOIN film_category fc ON fc.film_id = f.film_id
        JOIN category c ON c.category_id = fc.category_id
        WHERE c.name = v_categorie
        ORDER BY f.title;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Films de la catégorie ' || v_categorie || ' :');

    FOR r IN c_films LOOP
        v_nb := v_nb + 1;
        DBMS_OUTPUT.PUT_LINE(r.title || ' - ' || r.length || ' min - ' || r.rental_rate || ' $');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Total : ' || v_nb || ' films');
END;
/


-- 3. Fonctions

CREATE OR REPLACE FUNCTION f_total_client (p_customer_id IN customer.customer_id%TYPE)
RETURN NUMBER AS
    v_total NUMBER;
BEGIN
    SELECT SUM(amount) INTO v_total
    FROM payment
    WHERE customer_id = p_customer_id;

    IF v_total IS NULL THEN
        v_total := 0;
    END IF;

    RETURN (v_total);
END f_total_client;
/
SHOW ERRORS;

CREATE OR REPLACE FUNCTION f_copies_disponibles (p_film_id  IN film.film_id%TYPE,
                                                 p_store_id IN store.store_id%TYPE)
RETURN NUMBER AS
    v_total NUMBER;
    v_loues NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_total
    FROM inventory
    WHERE film_id = p_film_id AND store_id = p_store_id;

    SELECT COUNT(*) INTO v_loues
    FROM rental r
    JOIN inventory i ON i.inventory_id = r.inventory_id
    WHERE i.film_id = p_film_id
      AND i.store_id = p_store_id
      AND r.return_date IS NULL;

    RETURN (v_total - v_loues);
END f_copies_disponibles;
/
SHOW ERRORS;

CREATE OR REPLACE FUNCTION f_jours_retard (p_rental_id IN rental.rental_id%TYPE)
RETURN NUMBER AS
    v_rental_date rental.rental_date%TYPE;
    v_return_date rental.return_date%TYPE;
    v_duree       film.rental_duration%TYPE;
    v_jours       NUMBER(5);
BEGIN
    SELECT r.rental_date, r.return_date, f.rental_duration
    INTO v_rental_date, v_return_date, v_duree
    FROM rental r
    JOIN inventory i ON i.inventory_id = r.inventory_id
    JOIN film f ON f.film_id = i.film_id
    WHERE r.rental_id = p_rental_id;

    IF v_return_date IS NULL THEN
        v_return_date := SYSDATE;
    END IF;

    v_jours := (v_return_date - v_rental_date) - v_duree;

    IF v_jours < 0 THEN
        v_jours := 0;
    END IF;

    RETURN (v_jours);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Location inconnue : ' || p_rental_id);
        RETURN (NULL);
END f_jours_retard;
/
SHOW ERRORS;

-- tests des fonctions
SELECT f_total_client(1) FROM dual;
SELECT f_total_client(99999) FROM dual;
SELECT f_copies_disponibles(1, 1) FROM dual;

SELECT customer_id, first_name, last_name, f_total_client(customer_id) AS total
FROM customer
WHERE customer_id <= 5;

SELECT rental_id, rental_date, return_date, f_jours_retard(rental_id) AS jours_retard
FROM rental
WHERE customer_id = 1;

SELECT f_jours_retard(999999) FROM dual;


-- 4. Procédures

CREATE OR REPLACE PROCEDURE p_louer_film (p_customer_id  IN  rental.customer_id%TYPE,
                                          p_inventory_id IN  rental.inventory_id%TYPE,
                                          p_staff_id     IN  rental.staff_id%TYPE,
                                          p_rental_id    OUT rental.rental_id%TYPE)
AS
    v_existe   NUMBER;
    v_en_cours NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_existe FROM inventory WHERE inventory_id = p_inventory_id;

    IF v_existe = 0 THEN
        RAISE_APPLICATION_ERROR(-20001, 'Exemplaire inconnu : ' || p_inventory_id);
    END IF;

    SELECT COUNT(*) INTO v_en_cours
    FROM rental
    WHERE inventory_id = p_inventory_id AND return_date IS NULL;

    IF v_en_cours > 0 THEN
        RAISE_APPLICATION_ERROR(-20002, 'Exemplaire ' || p_inventory_id || ' déjà loué');
    END IF;

    SELECT MAX(rental_id) + 1 INTO p_rental_id FROM rental;

    INSERT INTO rental (rental_id, rental_date, inventory_id, customer_id, return_date, staff_id, last_update)
    VALUES (p_rental_id, SYSDATE, p_inventory_id, p_customer_id, NULL, p_staff_id, SYSDATE);

    -- au cas où un trigger change le numéro
    SELECT rental_id INTO p_rental_id
    FROM rental
    WHERE inventory_id = p_inventory_id AND return_date IS NULL;

    DBMS_OUTPUT.PUT_LINE('Location ' || p_rental_id || ' enregistrée');
END p_louer_film;
/
SHOW ERRORS;

CREATE OR REPLACE PROCEDURE p_augmenter_tarif (p_film_id IN  film.film_id%TYPE,
                                               p_taux    IN  NUMBER,
                                               p_nouveau OUT film.rental_rate%TYPE)
AS
    v_ancien film.rental_rate%TYPE;
BEGIN
    SELECT rental_rate INTO v_ancien FROM film WHERE film_id = p_film_id;

    UPDATE film
    SET rental_rate = rental_rate * (1 + p_taux)
    WHERE film_id = p_film_id;

    SELECT rental_rate INTO p_nouveau FROM film WHERE film_id = p_film_id;

    DBMS_OUTPUT.PUT_LINE('Film ' || p_film_id || ' : ' || v_ancien || ' $ -> ' || p_nouveau || ' $');
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Film inconnu : ' || p_film_id);
END p_augmenter_tarif;
/
SHOW ERRORS;


-- test : louer l'exemplaire 1
DECLARE
    v_rental_id rental.rental_id%TYPE;
BEGIN
    p_louer_film(1, 1, 1, v_rental_id);
    DBMS_OUTPUT.PUT_LINE('Numéro récupéré avec OUT : ' || v_rental_id);
    ROLLBACK;
END;
/
ROLLBACK;

-- test : louer deux fois le même exemplaire 
DECLARE
    v_rental_id rental.rental_id%TYPE;
BEGIN
    p_louer_film(1, 1, 1, v_rental_id);
    p_louer_film(2, 1, 1, v_rental_id);
END;
/
ROLLBACK;

-- test : augmenter le prix du film 1 de 10 %
DECLARE
    v_nouveau film.rental_rate%TYPE;
BEGIN
    p_augmenter_tarif(1, 0.10, v_nouveau);
    DBMS_OUTPUT.PUT_LINE('Nouveau prix récupéré avec OUT : ' || v_nouveau);
    ROLLBACK;
END;
/
ROLLBACK;

-- test : film qui n'existe pas
DECLARE
    v_nouveau film.rental_rate%TYPE;
BEGIN
    p_augmenter_tarif(99999, 0.10, v_nouveau);
END;
/


-- 5. Package PKG_LOCATION

CREATE OR REPLACE PACKAGE pkg_location IS
    FUNCTION f_total_client (p_customer_id IN customer.customer_id%TYPE) RETURN NUMBER;

    FUNCTION f_copies_disponibles (p_film_id  IN film.film_id%TYPE,
                                   p_store_id IN store.store_id%TYPE) RETURN NUMBER;

    FUNCTION f_jours_retard (p_rental_id IN rental.rental_id%TYPE) RETURN NUMBER;

    PROCEDURE p_louer_film (p_customer_id  IN  rental.customer_id%TYPE,
                            p_inventory_id IN  rental.inventory_id%TYPE,
                            p_staff_id     IN  rental.staff_id%TYPE,
                            p_rental_id    OUT rental.rental_id%TYPE);

    PROCEDURE p_augmenter_tarif (p_film_id IN  film.film_id%TYPE,
                                 p_taux    IN  NUMBER,
                                 p_nouveau OUT film.rental_rate%TYPE);
END pkg_location;
/
SHOW ERRORS;

CREATE OR REPLACE PACKAGE BODY pkg_location IS

    FUNCTION f_total_client (p_customer_id IN customer.customer_id%TYPE) RETURN NUMBER AS
        v_total NUMBER;
    BEGIN
        SELECT SUM(amount) INTO v_total FROM payment WHERE customer_id = p_customer_id;
        IF v_total IS NULL THEN
            v_total := 0;
        END IF;
        RETURN (v_total);
    END f_total_client;


    FUNCTION f_copies_disponibles (p_film_id  IN film.film_id%TYPE,
                                   p_store_id IN store.store_id%TYPE) RETURN NUMBER AS
        v_total NUMBER;
        v_loues NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_total
        FROM inventory
        WHERE film_id = p_film_id AND store_id = p_store_id;

        SELECT COUNT(*) INTO v_loues
        FROM rental r
        JOIN inventory i ON i.inventory_id = r.inventory_id
        WHERE i.film_id = p_film_id
          AND i.store_id = p_store_id
          AND r.return_date IS NULL;

        RETURN (v_total - v_loues);
    END f_copies_disponibles;


    FUNCTION f_jours_retard (p_rental_id IN rental.rental_id%TYPE) RETURN NUMBER AS
        v_rental_date rental.rental_date%TYPE;
        v_return_date rental.return_date%TYPE;
        v_duree       film.rental_duration%TYPE;
        v_jours       NUMBER(5);
    BEGIN
        SELECT r.rental_date, r.return_date, f.rental_duration
        INTO v_rental_date, v_return_date, v_duree
        FROM rental r
        JOIN inventory i ON i.inventory_id = r.inventory_id
        JOIN film f ON f.film_id = i.film_id
        WHERE r.rental_id = p_rental_id;

        IF v_return_date IS NULL THEN
            v_return_date := SYSDATE;
        END IF;
        v_jours := (v_return_date - v_rental_date) - v_duree;

        IF v_jours < 0 THEN
            v_jours := 0;
        END IF;
        RETURN (v_jours);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Location inconnue : ' || p_rental_id);
            RETURN (NULL);
    END f_jours_retard;


    PROCEDURE p_louer_film (p_customer_id  IN  rental.customer_id%TYPE,
                            p_inventory_id IN  rental.inventory_id%TYPE,
                            p_staff_id     IN  rental.staff_id%TYPE,
                            p_rental_id    OUT rental.rental_id%TYPE) AS
        v_existe   NUMBER;
        v_en_cours NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_existe FROM inventory WHERE inventory_id = p_inventory_id;
        IF v_existe = 0 THEN
            RAISE_APPLICATION_ERROR(-20001, 'Exemplaire inconnu : ' || p_inventory_id);
        END IF;

        SELECT COUNT(*) INTO v_en_cours
        FROM rental
        WHERE inventory_id = p_inventory_id AND return_date IS NULL;
        IF v_en_cours > 0 THEN
            RAISE_APPLICATION_ERROR(-20002, 'Exemplaire ' || p_inventory_id || ' déjà loué');
        END IF;

        SELECT MAX(rental_id) + 1 INTO p_rental_id FROM rental;

        INSERT INTO rental (rental_id, rental_date, inventory_id, customer_id, return_date, staff_id, last_update)
        VALUES (p_rental_id, SYSDATE, p_inventory_id, p_customer_id, NULL, p_staff_id, SYSDATE);

        SELECT rental_id INTO p_rental_id
        FROM rental
        WHERE inventory_id = p_inventory_id AND return_date IS NULL;

        DBMS_OUTPUT.PUT_LINE('Location ' || p_rental_id || ' enregistrée');
    END p_louer_film;


    PROCEDURE p_augmenter_tarif (p_film_id IN  film.film_id%TYPE,
                                 p_taux    IN  NUMBER,
                                 p_nouveau OUT film.rental_rate%TYPE) AS
        v_ancien film.rental_rate%TYPE;
    BEGIN
        SELECT rental_rate INTO v_ancien FROM film WHERE film_id = p_film_id;

        UPDATE film
        SET rental_rate = rental_rate * (1 + p_taux)
        WHERE film_id = p_film_id;

        SELECT rental_rate INTO p_nouveau FROM film WHERE film_id = p_film_id;

        DBMS_OUTPUT.PUT_LINE('Film ' || p_film_id || ' : ' || v_ancien || ' $ -> ' || p_nouveau || ' $');
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Film inconnu : ' || p_film_id);
    END p_augmenter_tarif;

END pkg_location;
/
SHOW ERRORS;


-- tests du package
SELECT pkg_location.f_total_client(1) FROM dual;
SELECT pkg_location.f_copies_disponibles(1, 1) FROM dual;

DECLARE
    v_rental_id rental.rental_id%TYPE;
    v_nouveau   film.rental_rate%TYPE;
BEGIN
    pkg_location.p_louer_film(1, 1, 1, v_rental_id);
    pkg_location.p_augmenter_tarif(1, 0.10, v_nouveau);
    ROLLBACK;
END;
/
ROLLBACK;





-- 6. Vérifications

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('F_TOTAL_CLIENT', 'F_COPIES_DISPONIBLES', 'F_JOURS_RETARD',
                      'P_LOUER_FILM', 'P_AUGMENTER_TARIF', 'PKG_LOCATION');
                      

SELECT COUNT(*) AS nb_rental_fin FROM rental;
SELECT COUNT(*) AS nb_payment_fin FROM payment;


-- 6 bis. Revenir à la copie (seulement si besoin)

-- payment avant rental à cause de la clé étrangère
-- DELETE FROM payment
-- WHERE payment_id NOT IN (SELECT payment_id FROM payment_sauv);

-- DELETE FROM rental
-- WHERE rental_id NOT IN (SELECT rental_id FROM rental_sauv);

-- COMMIT;

SELECT COUNT(*) FROM rental;
SELECT COUNT(*) FROM rental_sauv;
SELECT COUNT(*) FROM payment;
SELECT COUNT(*) FROM payment_sauv;


-- 7. Suppression (si besoin)
-- DROP TABLE payment_sauv;
-- DROP TABLE rental_sauv;
-- DROP PACKAGE pkg_location;
-- DROP PROCEDURE p_augmenter_tarif;
-- DROP PROCEDURE p_louer_film;
-- DROP FUNCTION f_jours_retard;
-- DROP FUNCTION f_copies_disponibles;
-- DROP FUNCTION f_total_client;