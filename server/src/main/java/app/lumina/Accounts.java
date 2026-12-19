package app.lumina;

import java.util.UUID;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
class Accounts {
    private final JdbcTemplate db;
    private final BCryptPasswordEncoder encoder;
    private final String fallbackHash;

    Accounts(JdbcTemplate db, BCryptPasswordEncoder encoder) {
        this.db = db;
        this.encoder = encoder;
        this.fallbackHash = encoder.encode(UUID.randomUUID().toString());
    }

    @Transactional
    public long register(String salon, String name, String email, String password) {
        String owner = Input.text(name, "o nome", 100);
        String business = Input.text(salon, "o nome do salão", 100);
        String login = Input.email(email);
        String hash = encoder.encode(Input.password(password));
        try {
            db.update("""
                    INSERT INTO salons(salon_name, owner_name, email, password_hash)
                    VALUES (?, ?, ?, ?)
                    """, business, owner, login, hash);
        } catch (DuplicateKeyException duplicate) {
            throw new ApiError(409, "Já existe uma conta com este e-mail.");
        }
        long id = db.queryForObject("SELECT id FROM salons WHERE email = ?", Long.class, login);
        db.update("INSERT INTO staff(salon_id, full_name, job_role) VALUES (?, ?, ?)",
                id, owner, "Proprietário");
        return id;
    }

    long authenticate(String email, String password) {
        record Credential(long id, String hash) {}
        var accounts = db.query("SELECT id, password_hash FROM salons WHERE email = ?",
                (rs, row) -> new Credential(rs.getLong(1), rs.getString(2)), Input.email(email));
        var account = accounts.isEmpty() ? new Credential(0, fallbackHash) : accounts.getFirst();
        if (!encoder.matches(Input.password(password), account.hash()) || account.id() == 0) {
            throw new ApiError(401, "E-mail ou senha incorretos.");
        }
        return account.id();
    }
}
