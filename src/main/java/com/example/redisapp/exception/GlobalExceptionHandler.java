package com.example.redisapp.exception;

import com.example.redisapp.dto.ErrorResponse;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.bind.support.WebExchangeBindException;
import org.springframework.web.server.ServerWebExchange;
import reactor.core.publisher.Mono;

import java.util.stream.Collectors;

@RestControllerAdvice
@Slf4j
public class GlobalExceptionHandler {

    @ExceptionHandler(RedisOperationException.class)
    public Mono<ResponseEntity<ErrorResponse>> handleRedisOperationException(
            RedisOperationException ex, ServerWebExchange exchange) {
        log.error("Redis operation error: {}", ex.getMessage(), ex);
        
        ErrorResponse errorResponse = ErrorResponse.of(
            "RedisOperationException",
            ex.getMessage(),
            exchange.getRequest().getPath().value(),
            HttpStatus.INTERNAL_SERVER_ERROR.value(),
            ex.getOperation(),
            ex.getKey()
        );
        
        return Mono.just(ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR).body(errorResponse));
    }

    @ExceptionHandler(RedisConnectionException.class)
    public Mono<ResponseEntity<ErrorResponse>> handleRedisConnectionException(
            RedisConnectionException ex, ServerWebExchange exchange) {
        log.error("Redis connection error: {}", ex.getMessage(), ex);
        
        ErrorResponse errorResponse = ErrorResponse.of(
            "RedisConnectionException",
            ex.getMessage(),
            exchange.getRequest().getPath().value(),
            HttpStatus.SERVICE_UNAVAILABLE.value()
        );
        
        return Mono.just(ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE).body(errorResponse));
    }

    @ExceptionHandler(RedisTimeoutException.class)
    public Mono<ResponseEntity<ErrorResponse>> handleRedisTimeoutException(
            RedisTimeoutException ex, ServerWebExchange exchange) {
        log.error("Redis timeout error: {}", ex.getMessage(), ex);
        
        ErrorResponse errorResponse = ErrorResponse.of(
            "RedisTimeoutException",
            ex.getMessage(),
            exchange.getRequest().getPath().value(),
            HttpStatus.REQUEST_TIMEOUT.value(),
            ex.getOperation(),
            null
        );
        
        return Mono.just(ResponseEntity.status(HttpStatus.REQUEST_TIMEOUT).body(errorResponse));
    }

    @ExceptionHandler(WebExchangeBindException.class)
    public Mono<ResponseEntity<ErrorResponse>> handleValidationException(
            WebExchangeBindException ex, ServerWebExchange exchange) {
        log.error("Validation error: {}", ex.getMessage());
        
        String validationErrors = ex.getBindingResult()
            .getFieldErrors()
            .stream()
            .map(FieldError::getDefaultMessage)
            .collect(Collectors.joining(", "));
        
        ErrorResponse errorResponse = ErrorResponse.of(
            "ValidationException",
            "Validation failed: " + validationErrors,
            exchange.getRequest().getPath().value(),
            HttpStatus.BAD_REQUEST.value()
        );
        
        return Mono.just(ResponseEntity.status(HttpStatus.BAD_REQUEST).body(errorResponse));
    }

    @ExceptionHandler(IllegalArgumentException.class)
    public Mono<ResponseEntity<ErrorResponse>> handleIllegalArgumentException(
            IllegalArgumentException ex, ServerWebExchange exchange) {
        log.error("Illegal argument error: {}", ex.getMessage(), ex);
        
        ErrorResponse errorResponse = ErrorResponse.of(
            "IllegalArgumentException",
            ex.getMessage(),
            exchange.getRequest().getPath().value(),
            HttpStatus.BAD_REQUEST.value()
        );
        
        return Mono.just(ResponseEntity.status(HttpStatus.BAD_REQUEST).body(errorResponse));
    }

    @ExceptionHandler(Exception.class)
    public Mono<ResponseEntity<ErrorResponse>> handleGenericException(
            Exception ex, ServerWebExchange exchange) {
        log.error("Unexpected error: {}", ex.getMessage(), ex);
        
        ErrorResponse errorResponse = ErrorResponse.of(
            "InternalServerError",
            "An unexpected error occurred: " + ex.getMessage(),
            exchange.getRequest().getPath().value(),
            HttpStatus.INTERNAL_SERVER_ERROR.value()
        );
        
        return Mono.just(ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR).body(errorResponse));
    }
}
