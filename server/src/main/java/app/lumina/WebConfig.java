package app.lumina;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import java.nio.file.Path;
import java.util.Set;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.cors.CorsUtils;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.ResourceHandlerRegistry;
import org.springframework.web.servlet.config.annotation.ViewControllerRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

@Configuration
class WebConfig implements WebMvcConfigurer {
    private final String ui;

    WebConfig(@Value("${lumina.ui}") String location) {
        String uri = location.isBlank() ? "classpath:/studio/"
                : Path.of(location).toAbsolutePath().normalize().toUri().toString();
        this.ui = uri.endsWith("/") ? uri : uri + "/";
    }

    @Override
    public void addViewControllers(ViewControllerRegistry views) {
        views.addViewController("/").setViewName("forward:/index.html");
    }

    @Override
    public void addResourceHandlers(ResourceHandlerRegistry resources) {
        resources.addResourceHandler("/**").addResourceLocations(ui);
    }

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(new SessionGuard()).addPathPatterns("/api/**");
    }

    private static final class SessionGuard implements HandlerInterceptor {
        private static final Set<String> PUBLIC = Set.of("/api/login", "/api/register", "/api/logout");

        @Override
        public boolean preHandle(HttpServletRequest req, HttpServletResponse res, Object handler) {
            res.setHeader("Cache-Control", "no-store");
            if (CorsUtils.isCorsRequest(req) || "cross-site".equals(req.getHeader("Sec-Fetch-Site"))) {
                throw new ApiError(403, "Acesse a API pelo mesmo endereço da aplicação.");
            }
            if (req.getContentLengthLong() > 32_768) {
                throw new ApiError(413, "O corpo da requisição ultrapassa 32 KB.");
            }
            if (PUBLIC.contains(req.getRequestURI())) return true;

            HttpSession session = req.getSession(false);
            if (session == null || !(session.getAttribute("salonId") instanceof Long id)) {
                throw new ApiError(401, "Entre na sua conta para continuar.");
            }
            req.setAttribute("salonId", id);
            return true;
        }
    }
}
