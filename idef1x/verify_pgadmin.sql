-- Проверка схемы в pgAdmin. Учебные данные в конце откатываются.
BEGIN;

DO $$
DECLARE
    demo_hotel int;
    demo_level int;
    demo_type int;
    room_one int;
    room_two int;
    demo_service int;
    demo_customer int;
    booking int;
    booking_line int;
BEGIN
    INSERT INTO hotel_booking.hotel (name, city, street_address, transit_details, room_stock_description)
    VALUES ('Учебный отель', 'Казань', 'Учебная улица, 1', 'Пять минут от остановки', 'Стандарт и комфорт')
    RETURNING hotel_id INTO demo_hotel;

    INSERT INTO hotel_booking.comfort_level (name) VALUES ('Учебный комфорт')
    RETURNING comfort_level_id INTO demo_level;
    INSERT INTO hotel_booking.room_type
        (comfort_level_id, name, single_beds, double_beds, has_tv, has_internet, bathroom_equipment)
    VALUES (demo_level, 'Двухместный', 0, 1, TRUE, TRUE, 'Душ и фен')
    RETURNING room_type_id INTO demo_type;

    INSERT INTO hotel_booking.room (hotel_id, room_type_id, room_number)
    VALUES (demo_hotel, demo_type, '201') RETURNING room_id INTO room_one;
    INSERT INTO hotel_booking.room (hotel_id, room_type_id, room_number)
    VALUES (demo_hotel, demo_type, '202') RETURNING room_id INTO room_two;
    INSERT INTO hotel_booking.room_rate (room_id, valid_from, nightly_price)
    VALUES (room_one, DATE '2026-12-01', 4500), (room_two, DATE '2026-12-01', 5000);

    INSERT INTO hotel_booking.service (name) VALUES ('Учебный завтрак')
    RETURNING service_id INTO demo_service;
    INSERT INTO hotel_booking.room_service_rate (room_id, service_id, price)
    VALUES (room_one, demo_service, 650);

    INSERT INTO hotel_booking.customer (surname, given_name, passport_country, passport_number)
    VALUES ('Учебный', 'Гость', 'RU', 'DEMO-000123')
    RETURNING customer_id INTO demo_customer;
    INSERT INTO hotel_booking.reservation (customer_id)
    VALUES (demo_customer) RETURNING reservation_id INTO booking;

    INSERT INTO hotel_booking.reservation_room
        (reservation_id, room_id, check_in, check_out, agreed_nightly_price)
    VALUES (booking, room_one, DATE '2026-12-16', DATE '2026-12-18', 4500)
    RETURNING reservation_room_id INTO booking_line;
    INSERT INTO hotel_booking.reservation_room
        (reservation_id, room_id, check_in, check_out, agreed_nightly_price)
    VALUES (booking, room_two, DATE '2026-12-17', DATE '2026-12-18', 5000),
           (booking, room_one, DATE '2026-12-18', DATE '2026-12-19', 4500);

    INSERT INTO hotel_booking.reservation_guest (reservation_room_id, guest_no, surname, given_name)
    VALUES (booking_line, 1, 'Учебная', 'Гостья');
    INSERT INTO hotel_booking.reservation_service
        (reservation_room_id, service_id, quantity, agreed_unit_price)
    VALUES (booking_line, demo_service, 2, 650);
    INSERT INTO hotel_booking.payment (reservation_id, amount, provider_reference)
    VALUES (booking, 19800, 'DEMO-PAYMENT-23');

    BEGIN
        INSERT INTO hotel_booking.reservation_room
            (reservation_id, room_id, check_in, check_out, agreed_nightly_price)
        VALUES (booking, room_one, DATE '2026-12-17', DATE '2026-12-18', 4500);
        RAISE EXCEPTION 'Пересекающаяся бронь прошла проверку';
    EXCEPTION WHEN exclusion_violation THEN
        RAISE NOTICE 'Пересекающаяся бронь отклонена';
    END;
END $$;

SELECT r.reservation_id, c.surname, c.given_name,
       COUNT(DISTINCT rr.room_id) AS rooms,
       COUNT(DISTINCT rr.reservation_room_id) AS booking_lines,
       MIN(p.amount) AS payment
FROM hotel_booking.reservation AS r
JOIN hotel_booking.customer AS c ON c.customer_id = r.customer_id
JOIN hotel_booking.reservation_room AS rr ON rr.reservation_id = r.reservation_id
JOIN hotel_booking.payment AS p ON p.reservation_id = r.reservation_id
WHERE p.provider_reference = 'DEMO-PAYMENT-23'
GROUP BY r.reservation_id, c.surname, c.given_name;

-- После просмотра результата выполните отдельно в том же Query Tool.
ROLLBACK;
