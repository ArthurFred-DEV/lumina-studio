package app.lumina;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api")
@ResponseStatus(HttpStatus.NO_CONTENT)
class AuthApi {
    record Registration(String salon, String name, String email, String password) {}
    record Login(String email, String password) {}

    private final Accounts accounts;

    AuthApi(Accounts accounts) {
        this.accounts = accounts;
    }

    @PostMapping("/register")
    void register(@RequestBody Registration data, HttpServletRequest request) {
        long id = accounts.register(data.salon(), data.name(), data.email(), data.password());
        startSession(request, id);
    }

    @PostMapping("/login")
    void login(@RequestBody Login data, HttpServletRequest request) {
        startSession(request, accounts.authenticate(data.email(), data.password()));
    }

    @PostMapping("/logout")
    void logout(HttpServletRequest request) {
        HttpSession old = request.getSession(false);
        if (old != null) old.invalidate();
    }

    private void startSession(HttpServletRequest request, long salonId) {
        logout(request);
        request.getSession(true).setAttribute("salonId", salonId);
    }
}
