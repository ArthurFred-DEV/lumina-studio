package app.lumina;

import java.nio.charset.StandardCharsets;
import java.time.DateTimeException;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Pattern;

final class Input {
    private static final Pattern EMAIL = Pattern.compile("[^\\s@]+@[^\\s@]+\\.[^\\s@]+");
    private static final Set<String> STATUSES = Set.of("scheduled", "completed", "cancelled");

    private Input() {}

    static String text(String raw, String field, int max) {
        String value = raw == null ? "" : raw.strip();
        if (value.isEmpty() || value.length() > max || value.chars().anyMatch(Character::isISOControl)) {
            throw ApiError.invalid("Confira " + field + " (1 a " + max + " caracteres).");
        }
        return value;
    }

    static String email(String raw) {
        String value = text(raw, "o e-mail", 254).toLowerCase(Locale.ROOT);
        if (value.length() > 254 || !EMAIL.matcher(value).matches()) {
            throw ApiError.invalid("Informe um e-mail válido.");
        }
        return value;
    }

    static String password(String value) {
        if (value == null || value.isBlank() || value.codePointCount(0, value.length()) < 8
                || value.getBytes(StandardCharsets.UTF_8).length > 72) {
            throw ApiError.invalid("A senha deve ter ao menos 8 caracteres e até 72 bytes em UTF-8.");
        }
        return value;
    }

    static LocalDate date(String value) {
        if (value != null && value.matches("[0-9]{4}-[0-9]{2}-[0-9]{2}")) {
            try {
                LocalDate date = LocalDate.parse(value);
                if (date.getYear() > 0) return date;
            } catch (DateTimeException ignored) {
                // Report both formatting errors and impossible calendar dates uniformly.
            }
        }
        throw ApiError.invalid("Informe uma data válida no formato AAAA-MM-DD.");
    }

    static int startMinute(String value) {
        if (value != null && value.matches("(?:[01][0-9]|2[0-3]):(?:00|15|30|45)")) {
            LocalTime time = LocalTime.parse(value);
            return time.getHour() * 60 + time.getMinute();
        }
        throw ApiError.invalid("O início deve seguir intervalos de 15 minutos no formato HH:mm.");
    }

    static void checkSlot(int start, int minutes, String status) {
        if (status == null || !STATUSES.contains(status)) {
            throw ApiError.invalid("Situação do agendamento inválida.");
        }
        if (start < 8 * 60 || start + minutes > 20 * 60) {
            throw ApiError.invalid("O atendimento deve ocorrer entre 08:00 e 20:00.");
        }
    }
}
