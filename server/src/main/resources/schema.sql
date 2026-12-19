CREATE TABLE IF NOT EXISTS salons (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    salon_name VARCHAR(100) NOT NULL,
    owner_name VARCHAR(100) NOT NULL,
    email VARCHAR(254) NOT NULL UNIQUE,
    password_hash VARCHAR(100) NOT NULL
);

CREATE TABLE IF NOT EXISTS staff (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    salon_id BIGINT NOT NULL REFERENCES salons(id),
    full_name VARCHAR(100) NOT NULL,
    job_role VARCHAR(80) NOT NULL,
    UNIQUE (salon_id, id)
);

CREATE TABLE IF NOT EXISTS clients (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    salon_id BIGINT NOT NULL REFERENCES salons(id),
    full_name VARCHAR(100) NOT NULL,
    phone VARCHAR(32) NOT NULL,
    UNIQUE (salon_id, id)
);

CREATE TABLE IF NOT EXISTS services (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    salon_id BIGINT NOT NULL REFERENCES salons(id),
    service_name VARCHAR(100) NOT NULL,
    minutes INTEGER NOT NULL CHECK (minutes BETWEEN 15 AND 240 AND MOD(minutes, 15) = 0),
    price_cents INTEGER NOT NULL CHECK (price_cents BETWEEN 0 AND 99999999),
    UNIQUE (salon_id, id)
);

CREATE TABLE IF NOT EXISTS bookings (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    salon_id BIGINT NOT NULL REFERENCES salons(id),
    staff_id BIGINT NOT NULL,
    client_id BIGINT NOT NULL,
    service_id BIGINT NOT NULL,
    booked_day DATE NOT NULL,
    start_min INTEGER NOT NULL CHECK (start_min >= 480 AND MOD(start_min, 15) = 0),
    booking_status VARCHAR(12) NOT NULL CHECK (booking_status IN ('scheduled', 'completed', 'cancelled')),
    minutes INTEGER NOT NULL CHECK (minutes BETWEEN 15 AND 240 AND MOD(minutes, 15) = 0),
    price_cents INTEGER NOT NULL CHECK (price_cents BETWEEN 0 AND 99999999),
    CHECK (start_min + minutes <= 1200),
    FOREIGN KEY (salon_id, staff_id) REFERENCES staff(salon_id, id),
    FOREIGN KEY (salon_id, client_id) REFERENCES clients(salon_id, id),
    FOREIGN KEY (salon_id, service_id) REFERENCES services(salon_id, id)
);

CREATE INDEX IF NOT EXISTS booking_agenda ON bookings(salon_id, staff_id, booked_day, start_min);
