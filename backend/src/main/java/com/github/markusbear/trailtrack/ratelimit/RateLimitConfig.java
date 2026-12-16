package com.github.markusbear.trailtrack.ratelimit;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.security.Principal;
import java.time.Clock;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.method.HandlerMethod;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/**
 * Applies the limits to endpoints marked {@link RateLimited}. Every request
 * counts, also those that are refused later on. Users are counted by account,
 * except for actions that are always counted by network address.
 */
@Configuration
@EnableConfigurationProperties(RateLimitProperties.class)
public class RateLimitConfig implements WebMvcConfigurer {

    private final RateLimitProperties properties;

    public RateLimitConfig(RateLimitProperties properties) {
        this.properties = properties;
    }

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        if (!properties.enabled()) {
            return;
        }
        RateLimiter limiter = new RateLimiter(properties.actions(), Clock.systemUTC());
        registry.addInterceptor(new HandlerInterceptor() {
            @Override
            public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
                RateLimited limited = handler instanceof HandlerMethod method
                        ? method.getMethodAnnotation(RateLimited.class) : null;
                if (limited != null) {
                    limiter.count(limited.value(), client(limited.value(), request));
                }
                return true;
            }
        });
    }

    private static String client(LimitedAction action, HttpServletRequest request) {
        Principal user = request.getUserPrincipal();
        return user == null || action.isByAddress() ? "address " + request.getRemoteAddr() : "user " + user.getName();
    }
}
