package com.example.redisapp.exception;

public class RedisConnectionException extends RuntimeException {
    
    public RedisConnectionException(String message) {
        super("Redis connection error: " + message);
    }

    public RedisConnectionException(String message, Throwable cause) {
        super("Redis connection error: " + message, cause);
    }
}
