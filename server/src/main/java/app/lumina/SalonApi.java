package app.lumina;

import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import static app.lumina.Models.*;

@RestController
@RequestMapping("/api")
@ResponseStatus(HttpStatus.NO_CONTENT)
class SalonApi {
    private final SalonStore store;

    SalonApi(SalonStore store) {
        this.store = store;
    }

    @GetMapping("/state")
    @ResponseStatus(HttpStatus.OK)
    State state(@RequestAttribute long salonId) {
        return store.state(salonId);
    }

    @PostMapping("/staff")
    void createStaff(@RequestAttribute long salonId, @RequestBody StaffInput input) {
        store.staff(salonId, null, input);
    }

    @PutMapping("/staff/{id}")
    void updateStaff(@RequestAttribute long salonId, @PathVariable long id, @RequestBody StaffInput input) {
        store.staff(salonId, id, input);
    }

    @PostMapping("/clients")
    void createClient(@RequestAttribute long salonId, @RequestBody ClientInput input) {
        store.client(salonId, null, input);
    }

    @PutMapping("/clients/{id}")
    void updateClient(@RequestAttribute long salonId, @PathVariable long id, @RequestBody ClientInput input) {
        store.client(salonId, id, input);
    }

    @PostMapping("/services")
    void createService(@RequestAttribute long salonId, @RequestBody ServiceInput input) {
        store.service(salonId, null, input);
    }

    @PutMapping("/services/{id}")
    void updateService(@RequestAttribute long salonId, @PathVariable long id, @RequestBody ServiceInput input) {
        store.service(salonId, id, input);
    }

    @PostMapping("/bookings")
    void createBooking(@RequestAttribute long salonId, @RequestBody BookingInput input) {
        store.booking(salonId, null, input);
    }

    @PutMapping("/bookings/{id}")
    void updateBooking(@RequestAttribute long salonId, @PathVariable long id, @RequestBody BookingInput input) {
        store.booking(salonId, id, input);
    }

    @DeleteMapping("/{resource}/{id}")
    void delete(@RequestAttribute long salonId, @PathVariable String resource, @PathVariable long id) {
        store.delete(salonId, resource, id);
    }
}
