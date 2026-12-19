package app.lumina;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.boot.web.servlet.context.ServletWebServerApplicationContext;

import static org.assertj.core.api.Assertions.assertThat;

/** Verifies the actual schema initialization and file database used outside the in-memory suite. */
class RestartTest {
    @TempDir Path folder;

    private ServletWebServerApplicationContext boot() {
        return (ServletWebServerApplicationContext) new SpringApplicationBuilder(Lumina.class)
                .registerShutdownHook(false)
                .run("--server.port=0", "--server.address=127.0.0.1",
                        "--lumina.ui=" + folder.resolve("web"),
                        "--spring.datasource.url=jdbc:h2:file:" + folder.resolve("storage/lumina"));
    }

    @Test
    void fileBackedSalonSurvivesRestartAndIndexIsServedFromConfiguredFolder() throws Exception {
        Files.createDirectory(folder.resolve("web"));
        Files.writeString(folder.resolve("web/index.html"), "<title>Lúmina</title>");
        String identity = UUID.randomUUID() + "@example.org";
        String password = UUID.randomUUID().toString();
        Models.State saved;

        try (var app = boot()) {
            var accounts = app.getBean(Accounts.class);
            var store = app.getBean(SalonStore.class);
            long salon = accounts.register("Flor", "Lia", identity, password);
            store.client(salon, null, new Models.ClientInput("Bia", ""));
            store.service(salon, null, new Models.ServiceInput("Cor", 90, 12000));
            var state = store.state(salon);
            store.booking(salon, null, new Models.BookingInput(state.staff().getFirst().id(),
                    state.clients().getFirst().id(), state.services().getFirst().id(),
                    "2028-01-08", "14:30", "scheduled"));
            saved = store.state(salon);
            assertThat(saved.bookings()).hasSize(1);
        }

        try (var reopened = boot(); var http = HttpClient.newHttpClient()) {
            long salon = reopened.getBean(Accounts.class).authenticate(identity, password);
            assertThat(reopened.getBean(SalonStore.class).state(salon)).isEqualTo(saved);

            var root = URI.create("http://127.0.0.1:" + reopened.getWebServer().getPort() + "/");
            var res = http.send(HttpRequest.newBuilder(root).build(), HttpResponse.BodyHandlers.ofString());
            assertThat(res.statusCode()).isEqualTo(200);
            assertThat(res.body()).isEqualTo("<title>Lúmina</title>");
        }
    }
}
