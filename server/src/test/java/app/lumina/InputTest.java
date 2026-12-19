package app.lumina;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class InputTest {
    @Test
    void passwordLimitCountsUtf8BytesAndMinimumCountsCodePoints() {
        assertThat(Input.password("á".repeat(36))).isEqualTo("á".repeat(36));
        for (String invalid : new String[]{null, " ".repeat(8), "á".repeat(37), "😀".repeat(7)}) {
            assertThatThrownBy(() -> Input.password(invalid)).isInstanceOf(ApiError.class);
        }
    }

    @Test
    void emailValidationNormalizesOnlyValidEntries() {
        assertThat(Input.email("  EXEMPLO@Example.ORG ")).isEqualTo("exemplo@example.org");
        for (String invalid : new String[]{"duplo@@example.org", "a@localhost", "a b@example.org"}) {
            assertThatThrownBy(() -> Input.email(invalid)).isInstanceOf(ApiError.class);
        }
    }

    @Test
    void calendarDatesCannotRollOverOrDefaultMissingFields() {
        assertThat(Input.date("2028-02-29").getDayOfMonth()).isEqualTo(29);
        for (String invalid : new String[]{"2028-2-29", "2028-02-30", "0000-01-01", "9/7/2028"}) {
            assertThatThrownBy(() -> Input.date(invalid)).isInstanceOf(ApiError.class);
        }
    }
}
