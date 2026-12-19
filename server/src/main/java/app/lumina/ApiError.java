package app.lumina;

import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.dao.TransientDataAccessException;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.HttpMediaTypeNotSupportedException;
import org.springframework.web.HttpRequestMethodNotSupportedException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import org.springframework.web.servlet.resource.NoResourceFoundException;

class ApiError extends RuntimeException {
    final int status;

    ApiError(int status, String message) {
        super(message);
        this.status = status;
    }

    static ApiError invalid(String reason) {
        return new ApiError(400, reason);
    }

    static ApiError missing() {
        return new ApiError(404, "Registro não encontrado neste salão.");
    }
}

@RestControllerAdvice
class ApiErrors {
    record Failure(String error) {}

    @ExceptionHandler(ApiError.class)
    ResponseEntity<Failure> known(ApiError error) {
        return ResponseEntity.status(error.status).body(new Failure(error.getMessage()));
    }

    @ExceptionHandler({HttpMessageNotReadableException.class, MethodArgumentTypeMismatchException.class})
    ResponseEntity<Failure> malformed() {
        return known(ApiError.invalid("Confira o formato dos dados enviados."));
    }

    @ExceptionHandler(HttpMediaTypeNotSupportedException.class)
    ResponseEntity<Failure> media() {
        return known(new ApiError(415, "Envie os dados no formato JSON."));
    }

    @ExceptionHandler(HttpRequestMethodNotSupportedException.class)
    ResponseEntity<Failure> method() {
        return known(new ApiError(405, "Método não permitido."));
    }

    @ExceptionHandler(NoResourceFoundException.class)
    ResponseEntity<Failure> path() {
        return known(new ApiError(404, "Recurso não encontrado."));
    }

    @ExceptionHandler(DataIntegrityViolationException.class)
    ResponseEntity<Failure> linked() {
        return known(new ApiError(409, "Há agendamentos vinculados a este registro."));
    }

    @ExceptionHandler(TransientDataAccessException.class)
    ResponseEntity<Failure> busy() {
        return known(new ApiError(503, "O banco está ocupado. Tente novamente em instantes."));
    }
}
