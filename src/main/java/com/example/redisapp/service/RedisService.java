package com.example.redisapp.service;

import com.example.redisapp.dto.KeyValueRequest;
import com.example.redisapp.dto.KeyValueResponse;
import com.example.redisapp.exception.RedisConnectionException;
import com.example.redisapp.exception.RedisOperationException;
import com.example.redisapp.exception.RedisTimeoutException;
import io.lettuce.core.RedisException;
import io.lettuce.core.api.reactive.RedisReactiveCommands;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Mono;
import reactor.util.retry.Retry;

import java.time.Duration;
import java.util.concurrent.TimeoutException;

@Service
@RequiredArgsConstructor
@Slf4j
public class RedisService {

    private final RedisReactiveCommands<String, String> redisCommands;

    @Value("${redis.retry.max-attempts:3}")
    private int maxRetryAttempts;

    @Value("${redis.retry.initial-delay:100}")
    private long initialRetryDelay;

    @Value("${redis.retry.max-delay:2000}")
    private long maxRetryDelay;

    @Value("${redis.operation.timeout:5000}")
    private long operationTimeoutMs;

    /**
     * Store a key-value pair in Redis with optional TTL
     */
    public Mono<KeyValueResponse> set(KeyValueRequest request) {
        log.debug("Setting key: {} with TTL: {}", request.getKey(), request.getTtl());
        
        return performRedisOperation("SET", request.getKey(), () -> {
            if (request.getTtl() != null && request.getTtl() > 0) {
                return redisCommands.setex(request.getKey(), request.getTtl(), request.getValue());
            } else {
                return redisCommands.set(request.getKey(), request.getValue());
            }
        })
        .then(Mono.fromCallable(() -> KeyValueResponse.stored(request.getKey())))
        .doOnSuccess(response -> log.info("Successfully stored key: {}", request.getKey()))
        .doOnError(error -> log.error("Failed to store key: {} - {}", request.getKey(), error.getMessage()));
    }

    /**
     * Retrieve a value by key from Redis
     */
    public Mono<KeyValueResponse> get(String key) {
        log.debug("Getting value for key: {}", key);
        
        return performRedisOperation("GET", key, () -> redisCommands.get(key))
            .map(value -> {
                if (value != null) {
                    log.info("Successfully retrieved value for key: {}", key);
                    return KeyValueResponse.success(key, value);
                } else {
                    log.info("Key not found: {}", key);
                    return KeyValueResponse.notFound(key);
                }
            })
            .doOnError(error -> log.error("Failed to get key: {} - {}", key, error.getMessage()));
    }

    /**
     * Check if a key exists in Redis
     */
    public Mono<Boolean> exists(String key) {
        log.debug("Checking existence of key: {}", key);
        
        return performRedisOperation("EXISTS", key, () -> redisCommands.exists(key))
            .map(count -> count > 0)
            .doOnSuccess(exists -> log.debug("Key {} exists: {}", key, exists))
            .doOnError(error -> log.error("Failed to check existence of key: {} - {}", key, error.getMessage()));
    }

    /**
     * Delete a key from Redis
     */
    public Mono<Boolean> delete(String key) {
        log.debug("Deleting key: {}", key);
        
        return performRedisOperation("DELETE", key, () -> redisCommands.del(key))
            .map(count -> count > 0)
            .doOnSuccess(deleted -> log.info("Key {} deleted: {}", key, deleted))
            .doOnError(error -> log.error("Failed to delete key: {} - {}", key, error.getMessage()));
    }

    /**
     * Set TTL for an existing key
     */
    public Mono<Boolean> expire(String key, long seconds) {
        log.debug("Setting TTL for key: {} to {} seconds", key, seconds);
        
        return performRedisOperation("EXPIRE", key, () -> redisCommands.expire(key, seconds))
            .doOnSuccess(result -> log.info("TTL set for key: {} - result: {}", key, result))
            .doOnError(error -> log.error("Failed to set TTL for key: {} - {}", key, error.getMessage()));
    }

    /**
     * Generic method to perform Redis operations with retry, timeout, and error handling
     */
    private <T> Mono<T> performRedisOperation(String operation, String key, java.util.function.Supplier<Mono<T>> redisOperation) {
        return redisOperation.get()
            .timeout(Duration.ofMillis(operationTimeoutMs))
            .retryWhen(createRetrySpec(operation, key))
            .onErrorMap(TimeoutException.class, ex -> 
                new RedisTimeoutException(operation, operationTimeoutMs, ex))
            .onErrorMap(RedisException.class, ex -> {
                if (isConnectionError(ex)) {
                    return new RedisConnectionException(ex.getMessage(), ex);
                } else {
                    return new RedisOperationException(operation, key, ex.getMessage(), ex);
                }
            })
            .onErrorMap(Exception.class, ex -> {
                if (!(ex instanceof RedisOperationException || 
                      ex instanceof RedisConnectionException || 
                      ex instanceof RedisTimeoutException)) {
                    return new RedisOperationException(operation, key, "Unexpected error: " + ex.getMessage(), ex);
                }
                return ex;
            });
    }

    /**
     * Create retry specification with exponential backoff
     */
    private Retry createRetrySpec(String operation, String key) {
        return Retry.backoff(maxRetryAttempts, Duration.ofMillis(initialRetryDelay))
            .maxBackoff(Duration.ofMillis(maxRetryDelay))
            .filter(this::isRetriableException)
            .doBeforeRetry(retrySignal -> 
                log.warn("Retrying {} operation for key: {} - attempt: {} - error: {}", 
                    operation, key, retrySignal.totalRetries() + 1, retrySignal.failure().getMessage()))
            .onRetryExhaustedThrow((retryBackoffSpec, retrySignal) -> {
                log.error("Retry exhausted for {} operation on key: {} after {} attempts", 
                    operation, key, retrySignal.totalRetries());
                return new RedisOperationException(operation, key, 
                    "Maximum retry attempts exceeded", retrySignal.failure());
            });
    }

    /**
     * Determine if an exception is retriable
     */
    private boolean isRetriableException(Throwable throwable) {
        // Retry on connection issues, timeouts, and certain Redis exceptions
        return throwable instanceof RedisConnectionException ||
               throwable instanceof TimeoutException ||
               (throwable instanceof RedisException && isConnectionError((RedisException) throwable)) ||
               throwable.getCause() instanceof java.net.ConnectException ||
               throwable.getCause() instanceof java.net.SocketTimeoutException;
    }

    /**
     * Check if Redis exception is related to connection issues
     */
    private boolean isConnectionError(RedisException ex) {
        String message = ex.getMessage().toLowerCase();
        return message.contains("connection") ||
               message.contains("timeout") ||
               message.contains("broken pipe") ||
               message.contains("connection reset") ||
               message.contains("unable to connect");
    }
}
