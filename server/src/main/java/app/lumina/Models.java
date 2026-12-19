package app.lumina;

import java.util.List;

final class Models {
    private Models() {}

    record Staff(long id, String name, String role) {}
    record Client(long id, String name, String phone) {}
    record Service(long id, String name, int minutes, int priceCents) {}
    record Booking(long id, long staffId, long clientId, long serviceId, String date, String time,
                   String status, int minutes, int priceCents) {}

    record State(String salon, String name, String email, List<Staff> staff, List<Client> clients,
                 List<Service> services, List<Booking> bookings) {}

    // Separate write DTOs keep the tenant, identifiers and booking snapshots server-owned.
    record StaffInput(String name, String role) {}
    record ClientInput(String name, String phone) {}
    record ServiceInput(String name, Integer minutes, Integer priceCents) {}
    record BookingInput(long staffId, long clientId, long serviceId, String date, String time, String status) {}
}
