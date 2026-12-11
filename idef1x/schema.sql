-- SQL Server 2019+. Execute in an empty laboratory database.
IF SCHEMA_ID(N'hotel_booking') IS NULL
    EXEC(N'CREATE SCHEMA hotel_booking');
GO

CREATE TABLE hotel_booking.hotel (
    hotel_id int IDENTITY CONSTRAINT PK_hotel PRIMARY KEY,
    name nvarchar(120) NOT NULL,
    city nvarchar(80) NOT NULL,
    street_address nvarchar(160) NOT NULL,
    transit_details nvarchar(500) NOT NULL,
    room_stock_description nvarchar(500) NOT NULL
);

CREATE TABLE hotel_booking.comfort_level (
    comfort_level_id int IDENTITY CONSTRAINT PK_comfort_level PRIMARY KEY,
    name nvarchar(50) NOT NULL CONSTRAINT UQ_comfort_level_name UNIQUE
);

CREATE TABLE hotel_booking.room_type (
    room_type_id int IDENTITY CONSTRAINT PK_room_type PRIMARY KEY,
    comfort_level_id int NOT NULL
        CONSTRAINT FK_room_type_comfort REFERENCES hotel_booking.comfort_level (comfort_level_id),
    name nvarchar(80) NOT NULL,
    single_beds tinyint NOT NULL,
    double_beds tinyint NOT NULL,
    has_tv bit NOT NULL,
    has_internet bit NOT NULL,
    bathroom_equipment nvarchar(250) NOT NULL,
    CONSTRAINT CK_room_type_beds CHECK (CONVERT(int, single_beds) + double_beds > 0)
);

CREATE TABLE hotel_booking.room (
    room_id int IDENTITY CONSTRAINT PK_room PRIMARY KEY,
    hotel_id int NOT NULL CONSTRAINT FK_room_hotel REFERENCES hotel_booking.hotel (hotel_id),
    room_type_id int NOT NULL
        CONSTRAINT FK_room_type REFERENCES hotel_booking.room_type (room_type_id),
    room_number nvarchar(20) NOT NULL,
    CONSTRAINT UQ_room_hotel_number UNIQUE (hotel_id, room_number)
);

CREATE TABLE hotel_booking.room_rate (
    room_id int NOT NULL CONSTRAINT FK_room_rate_room REFERENCES hotel_booking.room (room_id),
    valid_from date NOT NULL,
    nightly_price decimal(12, 2) NOT NULL CONSTRAINT CK_room_rate_price CHECK (nightly_price > 0),
    CONSTRAINT PK_room_rate PRIMARY KEY (room_id, valid_from)
);

CREATE TABLE hotel_booking.service (
    service_id int IDENTITY CONSTRAINT PK_service PRIMARY KEY,
    name nvarchar(80) NOT NULL CONSTRAINT UQ_service_name UNIQUE
);

CREATE TABLE hotel_booking.room_service_rate (
    room_id int NOT NULL
        CONSTRAINT FK_room_service_rate_room REFERENCES hotel_booking.room (room_id),
    service_id int NOT NULL
        CONSTRAINT FK_room_service_rate_service REFERENCES hotel_booking.service (service_id),
    price decimal(12, 2) NOT NULL CONSTRAINT CK_room_service_rate_price CHECK (price >= 0),
    CONSTRAINT PK_room_service_rate PRIMARY KEY (room_id, service_id)
);

CREATE TABLE hotel_booking.customer (
    customer_id int IDENTITY CONSTRAINT PK_customer PRIMARY KEY,
    surname nvarchar(80) NOT NULL,
    given_name nvarchar(80) NOT NULL,
    patronymic nvarchar(80) NULL,
    passport_country char(2) NOT NULL,
    passport_number nvarchar(25) NOT NULL,
    CONSTRAINT UQ_customer_passport UNIQUE (passport_country, passport_number)
);

CREATE TABLE hotel_booking.reservation (
    reservation_id int IDENTITY CONSTRAINT PK_reservation PRIMARY KEY,
    customer_id int NOT NULL
        CONSTRAINT FK_reservation_customer REFERENCES hotel_booking.customer (customer_id),
    booked_at datetime2(0) NOT NULL CONSTRAINT DF_reservation_booked DEFAULT SYSUTCDATETIME()
);

CREATE TABLE hotel_booking.reservation_room (
    reservation_room_id int IDENTITY CONSTRAINT PK_reservation_room PRIMARY KEY,
    reservation_id int NOT NULL
        CONSTRAINT FK_reservation_room_reservation REFERENCES hotel_booking.reservation (reservation_id),
    room_id int NOT NULL
        CONSTRAINT FK_reservation_room_room REFERENCES hotel_booking.room (room_id),
    check_in date NOT NULL,
    check_out date NOT NULL,
    agreed_nightly_price decimal(12, 2) NOT NULL
        CONSTRAINT CK_reservation_room_price CHECK (agreed_nightly_price > 0),
    cancelled_at datetime2(0) NULL,
    CONSTRAINT CK_reservation_room_dates CHECK (check_out > check_in)
);

CREATE INDEX IX_reservation_room_dates
    ON hotel_booking.reservation_room (room_id, check_in, check_out)
    WHERE cancelled_at IS NULL;

CREATE TABLE hotel_booking.reservation_guest (
    reservation_room_id int NOT NULL
        CONSTRAINT FK_reservation_guest_room REFERENCES hotel_booking.reservation_room (reservation_room_id),
    guest_no smallint NOT NULL CONSTRAINT CK_reservation_guest_no CHECK (guest_no > 0),
    surname nvarchar(80) NOT NULL,
    given_name nvarchar(80) NOT NULL,
    patronymic nvarchar(80) NULL,
    CONSTRAINT PK_reservation_guest PRIMARY KEY (reservation_room_id, guest_no)
);

CREATE TABLE hotel_booking.reservation_service (
    reservation_room_id int NOT NULL
        CONSTRAINT FK_reservation_service_room REFERENCES hotel_booking.reservation_room (reservation_room_id),
    service_id int NOT NULL
        CONSTRAINT FK_reservation_service_service REFERENCES hotel_booking.service (service_id),
    quantity smallint NOT NULL CONSTRAINT CK_reservation_service_quantity CHECK (quantity > 0),
    agreed_unit_price decimal(12, 2) NOT NULL CONSTRAINT CK_reservation_service_price CHECK (agreed_unit_price >= 0),
    CONSTRAINT PK_reservation_service PRIMARY KEY (reservation_room_id, service_id)
);

CREATE TABLE hotel_booking.payment (
    payment_id bigint IDENTITY CONSTRAINT PK_payment PRIMARY KEY,
    reservation_id int NOT NULL
        CONSTRAINT FK_payment_reservation REFERENCES hotel_booking.reservation (reservation_id),
    paid_at datetime2(0) NOT NULL CONSTRAINT DF_payment_paid DEFAULT SYSUTCDATETIME(),
    amount decimal(12, 2) NOT NULL CONSTRAINT CK_payment_amount CHECK (amount > 0),
    provider_reference nvarchar(120) NOT NULL CONSTRAINT UQ_payment_reference UNIQUE
);
GO

CREATE OR ALTER TRIGGER hotel_booking.tr_reservation_room_no_overlap
ON hotel_booking.reservation_room
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    -- Заезд возможен в день выезда другого гостя. Отменённые строки не блокируют номер.
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN hotel_booking.reservation_room AS r WITH (UPDLOCK, HOLDLOCK)
          ON r.room_id = i.room_id
         AND r.reservation_room_id <> i.reservation_room_id
         AND r.check_in < i.check_out
         AND i.check_in < r.check_out
        WHERE i.cancelled_at IS NULL AND r.cancelled_at IS NULL
    )
        THROW 51001, N'Номер уже забронирован на пересекающиеся даты.', 1;
END;
GO
