package com.github.markusbear.trailtrack.web;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.util.regex.Pattern;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;
import tools.jackson.core.JsonParser;
import tools.jackson.databind.DeserializationContext;
import tools.jackson.databind.JacksonModule;
import tools.jackson.databind.deser.jdk.StringDeserializer;
import tools.jackson.databind.deser.std.StdScalarDeserializer;
import tools.jackson.databind.module.SimpleModule;

/**
 * Refuses text with control characters in request bodies and query
 * parameters, with 400 and the field's name. Tabs and line breaks are
 * allowed. PostgreSQL cannot store the NUL character at all.
 */
@Configuration
public class ControlCharacterGuard implements WebMvcConfigurer {

    static final String MESSAGE = "Must not contain control characters";

    private static final Pattern CONTROL = Pattern.compile("[\\x00-\\x08\\x0B\\x0C\\x0E-\\x1F\\x7F]");

    /**
     * @param text any text
     * @return whether it holds a control character other than a tab or line break
     */
    static boolean hasControlCharacter(String text) {
        return text != null && CONTROL.matcher(text).find();
    }

    /** Checks every string in a JSON request body. */
    @Bean
    JacksonModule controlCharacterModule() {
        return new SimpleModule("ControlCharacterGuard").addDeserializer(String.class, new CheckedString());
    }

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(new HandlerInterceptor() {
            @Override
            public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
                request.getParameterMap().forEach((name, values) -> {
                    for (String value : values) {
                        if (hasControlCharacter(value)) {
                            throw new InvalidFieldException(name, MESSAGE);
                        }
                    }
                });
                return true;
            }
        });
    }

    private static final class CheckedString extends StdScalarDeserializer<String> {

        CheckedString() {
            super(String.class);
        }

        @Override
        public String deserialize(JsonParser parser, DeserializationContext context) {
            String value = StringDeserializer.instance.deserialize(parser, context);
            if (hasControlCharacter(value)) {
                throw new InvalidFieldException(parser.currentName(), MESSAGE);
            }
            return value;
        }
    }
}
