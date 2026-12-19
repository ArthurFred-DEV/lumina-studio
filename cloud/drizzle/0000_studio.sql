CREATE TABLE studios (
  owner TEXT PRIMARY KEY NOT NULL,
  salon TEXT NOT NULL,
  name TEXT NOT NULL,
  revision INTEGER NOT NULL DEFAULT 1,
  operation TEXT NOT NULL,
  updated TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
--> statement-breakpoint
CREATE TABLE staff (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  owner TEXT NOT NULL REFERENCES studios(owner),
  name TEXT NOT NULL,
  role TEXT NOT NULL,
  UNIQUE(owner, id)
);
--> statement-breakpoint
CREATE TABLE clients (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  owner TEXT NOT NULL REFERENCES studios(owner),
  name TEXT NOT NULL,
  phone TEXT NOT NULL,
  UNIQUE(owner, id)
);
--> statement-breakpoint
CREATE TABLE services (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  owner TEXT NOT NULL REFERENCES studios(owner),
  name TEXT NOT NULL,
  minutes INTEGER NOT NULL CHECK(minutes BETWEEN 15 AND 240 AND minutes % 15 = 0),
  priceCents INTEGER NOT NULL CHECK(priceCents BETWEEN 0 AND 99999999),
  UNIQUE(owner, id)
);
--> statement-breakpoint
CREATE TABLE bookings (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  owner TEXT NOT NULL REFERENCES studios(owner),
  staffId INTEGER NOT NULL,
  clientId INTEGER NOT NULL,
  serviceId INTEGER NOT NULL,
  date TEXT NOT NULL,
  time TEXT NOT NULL,
  status TEXT NOT NULL CHECK(status IN ('scheduled', 'completed', 'cancelled')),
  minutes INTEGER NOT NULL CHECK(minutes BETWEEN 15 AND 240 AND minutes % 15 = 0),
  priceCents INTEGER NOT NULL CHECK(priceCents BETWEEN 0 AND 99999999),
  FOREIGN KEY(owner, staffId) REFERENCES staff(owner, id),
  FOREIGN KEY(owner, clientId) REFERENCES clients(owner, id),
  FOREIGN KEY(owner, serviceId) REFERENCES services(owner, id)
);
--> statement-breakpoint
CREATE INDEX agenda ON bookings(owner, date, staffId, time);
--> statement-breakpoint
CREATE INDEX history ON bookings(owner, clientId);
--> statement-breakpoint
CREATE INDEX catalogue ON bookings(owner, serviceId);
