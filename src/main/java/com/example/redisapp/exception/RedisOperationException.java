package com.example.redisapp.exception;

public class RedisOperationException extends RuntimeException {
    private final String operation;
    private final String key;

    public RedisOperationException(String operation, String key, String message) {
        super(String.format("Redis %s operation failed for key '%s': %s", operation, key, message));
        this.operation = operation;
        this.key = key;
    }

    public RedisOperationException(String operation, String key, String message, Throwable cause) {
        super(String.format("Redis %s operation failed for key '%s': %s", operation, key, message), cause);
        this.operation = operation;
        this.key = key;
    }

    public String getOperation() {
        return operation;
    }

    public String getKey() {
        return key;
    }
}
