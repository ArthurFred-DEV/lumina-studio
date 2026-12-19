package app.lumina;

import java.time.LocalDate;
import java.time.LocalTime;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;
import static app.lumina.Models.*;

@Repository
@Transactional(isolation = Isolation.READ_COMMITTED)
class SalonStore {
    private final JdbcTemplate db;

    SalonStore(JdbcTemplate db) {
        this.db = db;
    }

    // Acquire the same row lock before every mutation, including deletions and catalog edits.
    // READ_COMMITTED makes the winner's changes visible to the next transaction after it waits.
    private void lockSalon(long salon) {
        db.queryForObject("SELECT id FROM salons WHERE id = ? FOR UPDATE", Long.class, salon);
    }

    public State state(long salon) {
        lockSalon(salon);
        record Owner(String salon, String name, String email) {}
        var owner = db.queryForObject("SELECT salon_name, owner_name, email FROM salons WHERE id = ?",
                (rs, i) -> new Owner(rs.getString(1), rs.getString(2), rs.getString(3)), salon);
        var staff = db.query("""
                SELECT id, full_name, job_role FROM staff WHERE salon_id = ? ORDER BY id
                """, (rs, i) -> new Staff(rs.getLong(1), rs.getString(2), rs.getString(3)), salon);
        var clients = db.query("""
                SELECT id, full_name, phone FROM clients WHERE salon_id = ? ORDER BY full_name, id
                """, (rs, i) -> new Client(rs.getLong(1), rs.getString(2), rs.getString(3)), salon);
        var services = db.query("""
                SELECT id, service_name, minutes, price_cents FROM services
                WHERE salon_id = ? ORDER BY service_name, id
                """, (rs, i) -> new Service(rs.getLong(1), rs.getString(2), rs.getInt(3), rs.getInt(4)), salon);
        var bookings = db.query("""
                SELECT id, staff_id, client_id, service_id, booked_day, start_min, booking_status,
                       minutes, price_cents
                FROM bookings WHERE salon_id = ? ORDER BY booked_day, start_min, id
                """, (rs, i) -> new Booking(rs.getLong(1), rs.getLong(2), rs.getLong(3), rs.getLong(4),
                        rs.getObject(5, LocalDate.class).toString(),
                        LocalTime.ofSecondOfDay(rs.getInt(6) * 60L).toString(), rs.getString(7),
                        rs.getInt(8), rs.getInt(9)), salon);
        return new State(owner.salon(), owner.name(), owner.email(), staff, clients, services, bookings);
    }

    public void staff(long salon, Long id, StaffInput input) {
        String name = Input.text(input.name(), "o nome", 100);
        String role = Input.text(input.role(), "a função", 80);
        lockSalon(salon);
        if (id == null) {
            db.update("INSERT INTO staff(salon_id, full_name, job_role) VALUES (?, ?, ?)", salon, name, role);
        } else {
            requireOne(db.update("UPDATE staff SET full_name = ?, job_role = ? WHERE salon_id = ? AND id = ?",
                    name, role, salon, id));
        }
    }

    public void client(long salon, Long id, ClientInput input) {
        String name = Input.text(input.name(), "o nome", 100);
        String phone = input.phone() == null || input.phone().isBlank() ? "" : Input.text(input.phone(), "o telefone", 32);
        lockSalon(salon);
        if (id == null) {
            db.update("INSERT INTO clients(salon_id, full_name, phone) VALUES (?, ?, ?)", salon, name, phone);
        } else {
            requireOne(db.update("UPDATE clients SET full_name = ?, phone = ? WHERE salon_id = ? AND id = ?",
                    name, phone, salon, id));
        }
    }

    public void service(long salon, Long id, ServiceInput input) {
        String name = Input.text(input.name(), "o serviço", 100);
        Integer minutes = input.minutes();
        Integer price = input.priceCents();
        if (minutes == null || minutes < 15 || minutes > 240 || minutes % 15 != 0) {
            throw ApiError.invalid("A duração deve ser de 15 a 240 minutos em intervalos de 15.");
        }
        if (price == null || price < 0 || price > 99_999_999) {
            throw ApiError.invalid("Informe o preço em centavos entre 0 e 99.999.999.");
        }
        lockSalon(salon);
        if (id == null) {
            db.update("""
                    INSERT INTO services(salon_id, service_name, minutes, price_cents)
                    VALUES (?, ?, ?, ?)
                    """, salon, name, minutes, price);
        } else {
            requireOne(db.update("""
                    UPDATE services SET service_name = ?, minutes = ?, price_cents = ?
                    WHERE salon_id = ? AND id = ?
                    """, name, minutes, price, salon, id));
        }
    }

    public void booking(long salon, Long id, BookingInput input) {
        LocalDate day = Input.date(input.date());
        int start = Input.startMinute(input.time());
        lockSalon(salon);
        if (!db.queryForObject("""
                SELECT EXISTS(SELECT 1 FROM staff WHERE salon_id = ? AND id = ?)
                   AND EXISTS(SELECT 1 FROM clients WHERE salon_id = ? AND id = ?)
                """, Boolean.class, salon, input.staffId(), salon, input.clientId())) {
            throw ApiError.missing();
        }
        Snapshot slot = snapshot(salon, id, input.serviceId());
        Input.checkSlot(start, slot.minutes(), input.status());

        // Half-open intervals allow a new appointment exactly when the last one ends.
        if (!"cancelled".equals(input.status()) && db.queryForObject("""
                SELECT EXISTS(
                    SELECT 1 FROM bookings
                    WHERE salon_id = ? AND staff_id = ? AND booked_day = ?
                      AND id <> ? AND booking_status <> 'cancelled'
                      AND start_min < ? AND start_min + minutes > ?
                )
                """, Boolean.class, salon, input.staffId(), day, id == null ? 0L : id,
                start + slot.minutes(), start)) {
            throw new ApiError(409, "Este profissional já tem um atendimento nesse horário.");
        }

        if (id == null) {
            db.update("""
                    INSERT INTO bookings(salon_id, staff_id, client_id, service_id, booked_day,
                                         start_min, booking_status, minutes, price_cents)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """, salon, input.staffId(), input.clientId(), input.serviceId(), day, start,
                    input.status(), slot.minutes(), slot.priceCents());
        } else {
            requireOne(db.update("""
                    UPDATE bookings SET staff_id = ?, client_id = ?, service_id = ?, booked_day = ?,
                           start_min = ?, booking_status = ?, minutes = ?, price_cents = ?
                    WHERE salon_id = ? AND id = ?
                    """, input.staffId(), input.clientId(), input.serviceId(), day, start,
                    input.status(), slot.minutes(), slot.priceCents(), salon, id));
        }
    }

    private record Snapshot(long serviceId, int minutes, int priceCents) {}

    private Snapshot snapshot(long salon, Long bookingId, long serviceId) {
        if (bookingId != null) {
            var previous = db.query("""
                    SELECT service_id, minutes, price_cents FROM bookings WHERE salon_id = ? AND id = ?
                    """, (rs, i) -> new Snapshot(rs.getLong(1), rs.getInt(2), rs.getInt(3)), salon, bookingId);
            if (previous.isEmpty()) throw ApiError.missing();
            if (previous.getFirst().serviceId() == serviceId) return previous.getFirst();
        }
        return db.query("SELECT minutes, price_cents FROM services WHERE salon_id = ? AND id = ?",
                (rs, i) -> new Snapshot(serviceId, rs.getInt(1), rs.getInt(2)), salon, serviceId)
                .stream().findFirst().orElseThrow(ApiError::missing);
    }

    public void delete(long salon, String resource, long id) {
        String sql = switch (resource) {
            case "bookings" -> "DELETE FROM bookings WHERE salon_id = ? AND id = ?";
            case "staff" -> "DELETE FROM staff WHERE salon_id = ? AND id = ?";
            case "services" -> "DELETE FROM services WHERE salon_id = ? AND id = ?";
            case "clients" -> "DELETE FROM clients WHERE salon_id = ? AND id = ?";
            default -> throw ApiError.missing();
        };
        lockSalon(salon);
        requireOne(db.update(sql, salon, id));
    }

    private static void requireOne(int changed) {
        if (changed != 1) throw ApiError.missing();
    }
}
