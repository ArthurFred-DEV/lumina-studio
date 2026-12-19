package app.lumina;

import app.lumina.Models.BookingInput;
import app.lumina.Models.ClientInput;
import app.lumina.Models.ServiceInput;
import app.lumina.Models.StaffInput;
import app.lumina.Models.State;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.CookieManager;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;

import static org.assertj.core.api.Assertions.assertThat;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT, properties = {
        "spring.datasource.url=jdbc:h2:mem:lumina-tests;DB_CLOSE_DELAY=-1;LOCK_TIMEOUT=10000",
        "server.address=127.0.0.1"
})
class SalonHttpTest {
    @LocalServerPort int port;
    @Autowired ObjectMapper json;

    private static final String DAY = "2028-02-29";
    private static final String PASSWORD = UUID.randomUUID().toString();
    private static final ServiceInput STANDARD = new ServiceInput("Corte", 60, 8050);
    private static final ClientInput CLIENT = new ClientInput("Bia", "11 0000-0000");

    private final class Browser {
        final HttpClient http = HttpClient.newBuilder().cookieHandler(new CookieManager()).build();
        final String email = UUID.randomUUID() + "@example.org";

        HttpResponse<String> call(String method, String path, Object body) throws Exception {
            var uri = URI.create("http://127.0.0.1:" + port + "/api/" + path);
            var req = HttpRequest.newBuilder(uri).timeout(Duration.ofSeconds(15))
                    .header("Content-Type", "application/json")
                    .method(method, body == null ? HttpRequest.BodyPublishers.noBody()
                            : HttpRequest.BodyPublishers.ofString(json.writeValueAsString(body)));
            return http.send(req.build(), HttpResponse.BodyHandlers.ofString());
        }

        HttpResponse<String> expect(String method, String path, Object body, int code) throws Exception {
            var result = call(method, path, body);
            assertThat(result.statusCode()).as("%s %s: %s", method, path, result.body()).isEqualTo(code);
            if (code >= 400) assertThat(json.readTree(result.body()).path("error").asText()).isNotBlank();
            return result;
        }

        HttpResponse<String> register() throws Exception {
            return expect("POST", "register", new AuthApi.Registration("Salão de teste", "Lia", email, PASSWORD), 204);
        }

        State state() throws Exception {
            return json.readValue(expect("GET", "state", null, 200).body(), State.class);
        }

        void create(String resource, Object data) throws Exception {
            expect("POST", resource, data, 204);
        }
    }

    private record Fixture(Browser user, long staffId, long clientId, long serviceId) {
        BookingInput at(String time) {
            return new BookingInput(staffId, clientId, serviceId, DAY, time, "scheduled");
        }
    }

    private Fixture fixture() throws Exception {
        var user = new Browser();
        user.register();
        user.create("clients", CLIENT);
        user.create("services", STANDARD);
        var data = user.state();
        return new Fixture(user, data.staff().getFirst().id(), data.clients().getFirst().id(),
                data.services().getFirst().id());
    }

    @Test
    void registrationSetsCookieAndLoginReopensOnlyItsOwnSalon() throws Exception {
        var user = new Browser();
        user.expect("GET", "state", null, 401);
        user.expect("POST", "clients", CLIENT, 401);
        var signup = user.register();
        assertThat(signup.headers().firstValue("Set-Cookie")).hasValueSatisfying(value ->
                assertThat(value).contains("LUMINA_SESSION=", "HttpOnly", "SameSite=Strict"));
        var state = user.state();
        assertThat(state.email()).isEqualTo(user.email);
        assertThat(state.salon()).isEqualTo("Salão de teste");
        assertThat(state.staff()).singleElement().satisfies(member -> {
            assertThat(member.name()).isEqualTo("Lia");
            assertThat(member.role()).isEqualTo("Proprietário");
        });
        user.expect("POST", "register", new AuthApi.Registration(
                "Outro", "Mia", user.email.toUpperCase(java.util.Locale.ROOT), PASSWORD), 409);
        user.create("logout", null);
        user.expect("GET", "state", null, 401);
        user.expect("POST", "login", new AuthApi.Login(user.email, PASSWORD + "x"), 401);
        user.create("login", new AuthApi.Login("  " + user.email + "  ", PASSWORD));
        var response = user.expect("GET", "state", null, 200);
        assertThat(response.headers().firstValue("Cache-Control")).hasValue("no-store");
        assertThat(response.body()).doesNotContain("password", PASSWORD, "salonId");
        assertThat(user.state()).isEqualTo(state);
    }

    @Test
    void clientSuppliedTenantAndForeignIdentifiersCannotCrossSalons() throws Exception {
        var first = fixture();
        var second = fixture();
        first.user.create("bookings", first.at("09:00"));
        var original = first.user.state();
        var other = second.user;
        assertThat(other.state().bookings()).isEmpty();
        other.create("clients", Map.of("name", "Eva", "salonId", first.staffId));
        assertThat(other.state().clients()).hasSize(2);

        other.expect("PUT", "staff/" + first.staffId, new StaffInput("Eva", "Colorista"), 404);
        other.expect("PUT", "clients/" + first.clientId, CLIENT, 404);
        other.expect("PUT", "services/" + first.serviceId, STANDARD, 404);
        long id = original.bookings().getFirst().id();
        other.expect("PUT", "bookings/" + id, second.at("09:00"), 404);
        for (String path : List.of("staff/" + first.staffId, "clients/" + first.clientId,
                "services/" + first.serviceId, "bookings/" + id)) {
            other.expect("DELETE", path, null, 404);
        }

        for (var keys : List.of(new Fixture(other, first.staffId, second.clientId, second.serviceId),
                new Fixture(other, second.staffId, first.clientId, second.serviceId),
                new Fixture(other, second.staffId, second.clientId, first.serviceId))) {
            other.expect("POST", "bookings", keys.at("09:00"), 404);
        }
        other.create("bookings", second.at("09:00"));
        assertThat(first.user.state()).isEqualTo(original);
        assertThat(other.state().bookings()).singleElement()
                .satisfies(b -> assertThat(b.clientId()).isEqualTo(second.clientId));
    }

    @Test
    void conflictingRequestsCommitOnlyOneReservation() throws Exception {
        var f = fixture();
        var secondSession = new Browser();
        secondSession.create("login", new AuthApi.Login(f.user.email, PASSWORD));
        var barrier = new CyclicBarrier(2);
        try (var pool = Executors.newFixedThreadPool(2)) {
            var first = pool.submit(() -> {
                barrier.await(10, TimeUnit.SECONDS);
                return f.user.call("POST", "bookings", f.at("09:00")).statusCode();
            });
            var second = pool.submit(() -> {
                barrier.await(10, TimeUnit.SECONDS);
                return secondSession.call("POST", "bookings", f.at("09:15")).statusCode();
            });
            assertThat(List.of(first.get(20, TimeUnit.SECONDS), second.get(20, TimeUnit.SECONDS)))
                    .containsExactlyInAnyOrder(204, 409);
        }
        assertThat(f.user.state().bookings()).hasSize(1);
    }

    @Test
    void adjacentSlotsSeparateProfessionalsAndCancellationCanReuseTime() throws Exception {
        var f = fixture();
        var user = f.user;
        user.create("bookings", f.at("08:00"));
        user.create("bookings", f.at("09:00"));
        user.create("bookings", f.at("19:00"));
        user.expect("POST", "bookings", f.at("08:45"), 409);
        user.create("staff", new StaffInput("Mia", "Manicure"));
        var state = user.state();
        user.create("bookings", new BookingInput(state.staff().getLast().id(), f.clientId, f.serviceId,
                DAY, "08:00", "scheduled"));
        user.create("bookings", new BookingInput(f.staffId, f.clientId, f.serviceId,
                "2028-03-01", "08:00", "scheduled"));

        String path = "bookings/" + state.bookings().getFirst().id();
        user.expect("PUT", path, new BookingInput(f.staffId, f.clientId, f.serviceId,
                DAY, "08:00", "cancelled"), 204);
        user.create("bookings", f.at("08:00"));
        user.expect("PUT", path, f.at("08:00"), 409);
        assertThat(user.state().bookings()).hasSize(6);
    }

    @Test
    void reservationSnapshotsPersistUntilAnotherServiceIsSelected() throws Exception {
        var f = fixture();
        var user = f.user;
        user.create("bookings", Map.of("staffId", f.staffId, "clientId", f.clientId,
                "serviceId", f.serviceId, "time", "11:00", "date", DAY, "status", "scheduled",
                "minutes", 30, "priceCents", 1));
        String path = "bookings/" + user.state().bookings().getFirst().id();
        user.expect("PUT", "services/" + f.serviceId, new ServiceInput("Corte", 30, 7000), 204);
        user.expect("PUT", path, new BookingInput(f.staffId, f.clientId, f.serviceId,
                DAY, "12:00", "completed"), 204);
        var completed = user.state().bookings().getFirst();
        assertThat(completed.minutes()).isEqualTo(60);
        assertThat(completed.priceCents()).isEqualTo(8050);
        assertThat(completed.status()).isEqualTo("completed");
        user.expect("POST", "bookings", f.at("12:45"), 409);
        user.create("services", new ServiceInput("Escova", 15, 900));
        var newId = user.state().services().stream().filter(service -> service.id() != f.serviceId)
                .findFirst().orElseThrow().id();
        user.expect("PUT", path, new BookingInput(f.staffId, f.clientId, newId, DAY, "12:00", "scheduled"), 204);
        var changed = user.state().bookings().getFirst();
        assertThat(changed.priceCents()).isEqualTo(900);
        assertThat(changed.minutes()).isEqualTo(15);
    }

    @Test
    void catalogEditsAndDeletesRespectReferences() throws Exception {
        var f = fixture();
        var user = f.user;
        user.create("bookings", f.at("10:30"));
        var staff = "staff/" + f.staffId;
        var service = "services/" + f.serviceId;
        var client = "clients/" + f.clientId;
        user.expect("PUT", staff, new StaffInput("Laura", "Esteticista"), 204);
        user.expect("PUT", client, new ClientInput("Iara", null), 204);
        var updated = user.state();
        assertThat(updated.staff().getFirst().name()).isEqualTo("Laura");
        assertThat(updated.clients().getFirst().name()).isEqualTo("Iara");
        assertThat(updated.clients().getFirst().phone()).isEmpty();
        for (var path : List.of(staff, service, client)) {
            user.expect("DELETE", path, null, 409);
        }
        user.expect("DELETE", "bookings/" + updated.bookings().getFirst().id(), null, 204);
        for (var path : List.of(staff, service, client)) {
            user.expect("DELETE", path, null, 204);
            user.expect("DELETE", path, null, 404);
        }
        assertThat(user.state().staff()).isEmpty();
    }

    @Test
    void malformedTimesDatesAndCatalogEntriesDoNotReachTheDatabase() throws Exception {
        var f = fixture();
        var user = f.user;
        for (String time : List.of("07:45", "8:00", "08:10", "09:00:30", "19:15", "20:00", "24:00")) {
            user.expect("POST", "bookings", f.at(time), 400);
        }
        user.expect("POST", "bookings", new BookingInput(f.staffId, f.clientId, f.serviceId,
                "2027-02-29", "11:00", "scheduled"), 400);
        user.expect("POST", "bookings", new BookingInput(f.staffId, f.clientId, f.serviceId,
                DAY, "11:00", "finished"), 400);
        for (int duration : List.of(0, 10, 16, 61, 255)) {
            user.expect("POST", "services", new ServiceInput("Teste", duration, 0), 400);
        }
        user.expect("POST", "services", new ServiceInput("Teste", 30, -1), 400);
        user.expect("POST", "services", Map.of("name", "Teste", "minutes", 15, "priceCents", 1.25), 400);
        user.expect("POST", "clients", new ClientInput(" ", ""), 400);
        user.expect("POST", "staff", new StaffInput("Ana", ""), 400);
        assertThat(user.state().bookings()).isEmpty();
        assertThat(user.state().services()).hasSize(1);
    }
}
