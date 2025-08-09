package com.example.redisapp.controller;

import com.example.redisapp.dto.ErrorResponse;
import com.example.redisapp.dto.KeyValueRequest;
import com.example.redisapp.dto.KeyValueResponse;
import com.example.redisapp.exception.RedisConnectionException;
import com.example.redisapp.exception.RedisOperationException;
import com.example.redisapp.exception.RedisTimeoutException;
import com.example.redisapp.service.RedisService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ServerWebExchange;
import reactor.core.publisher.Mono;

@RestController
@RequestMapping("/api/redis")
@RequiredArgsConstructor
@Slf4j
public class RedisController {

    private final RedisService redisService;

    /**
     * Store a key-value pair in Redis
     */
    @PostMapping("/set")
    public Mono<ResponseEntity<KeyValueResponse>> set(@Valid @RequestBody KeyValueRequest request,
                                                     ServerWebExchange exchange) {
        log.info("Received request to store key: {}", request.getKey());
        
        return redisService.set(request)
            .map(response -> ResponseEntity.ok(response))
            .onErrorResume(ex -> handleError(ex, exchange.getRequest().getPath().value(), "SET", request.getKey()));
    }

    /**
     * Retrieve a value by key from Redis
     */
    @GetMapping("/get/{key}")
    public Mono<ResponseEntity<KeyValueResponse>> get(@PathVariable String key,
                                                     ServerWebExchange exchange) {
        log.info("Received request to get key: {}", key);
        
        return redisService.get(key)
            .map(response -> {
                if (response.isFound()) {
                    return ResponseEntity.ok(response);
                } else {
                    return ResponseEntity.status(HttpStatus.NOT_FOUND).body(response);
                }
            })
            .onErrorResume(ex -> handleError(ex, exchange.getRequest().getPath().value(), "GET", key));
    }

    /**
     * Check if a key exists in Redis
     */
    @GetMapping("/exists/{key}")
    public Mono<ResponseEntity<Boolean>> exists(@PathVariable String key,
                                               ServerWebExchange exchange) {
        log.info("Received request to check existence of key: {}", key);
        
        return redisService.exists(key)
            .map(ResponseEntity::ok)
            .onErrorResume(ex -> handleBooleanError(ex, exchange.getRequest().getPath().value(), "EXISTS", key));
    }

    /**
     * Delete a key from Redis
     */
    @DeleteMapping("/delete/{key}")
    public Mono<ResponseEntity<Boolean>> delete(@PathVariable String key,
                                               ServerWebExchange exchange) {
        log.info("Received request to delete key: {}", key);
        
        return redisService.delete(key)
            .map(ResponseEntity::ok)
            .onErrorResume(ex -> handleBooleanError(ex, exchange.getRequest().getPath().value(), "DELETE", key));
    }

    /**
     * Set TTL for an existing key
     */
    @PutMapping("/expire/{key}/{seconds}")
    public Mono<ResponseEntity<Boolean>> expire(@PathVariable String key,
                                               @PathVariable long seconds,
                                               ServerWebExchange exchange) {
        log.info("Received request to set TTL for key: {} to {} seconds", key, seconds);
        
        return redisService.expire(key, seconds)
            .map(ResponseEntity::ok)
            .onErrorResume(ex -> handleBooleanError(ex, exchange.getRequest().getPath().value(), "EXPIRE", key));
    }

    /**
     * Handle errors for KeyValueResponse endpoints
     */
    private Mono<ResponseEntity<KeyValueResponse>> handleError(Throwable ex, String path, String operation, String key) {
        log.error("Error in {} operation for key: {} - {}", operation, key, ex.getMessage(), ex);
        
        HttpStatus status = determineHttpStatus(ex);
        ErrorResponse errorResponse = ErrorResponse.of(
            ex.getClass().getSimpleName(),
            ex.getMessage(),
            path,
            status.value(),
            operation,
            key
        );
        
        return Mono.just(ResponseEntity.status(status).body(
            new KeyValueResponse(key, null, false, errorResponse.getMessage())
        ));
    }

    /**
     * Handle errors for Boolean endpoints
     */
    private Mono<ResponseEntity<Boolean>> handleBooleanError(Throwable ex, String path, String operation, String key) {
        log.error("Error in {} operation for key: {} - {}", operation, key, ex.getMessage(), ex);
        
        HttpStatus status = determineHttpStatus(ex);
        return Mono.just(ResponseEntity.status(status).build());
    }

    /**
     * Determine appropriate HTTP status based on exception type
     */
    private HttpStatus determineHttpStatus(Throwable ex) {
        if (ex instanceof RedisTimeoutException) {
            return HttpStatus.REQUEST_TIMEOUT;
        } else if (ex instanceof RedisConnectionException) {
            return HttpStatus.SERVICE_UNAVAILABLE;
        } else if (ex instanceof RedisOperationException) {
            return HttpStatus.INTERNAL_SERVER_ERROR;
        } else {
            return HttpStatus.INTERNAL_SERVER_ERROR;
        }
    }
}
