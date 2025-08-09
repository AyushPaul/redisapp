package com.example.redisapp.exception;

public class RedisTimeoutException extends RuntimeException {
    private final String operation;
    private final long timeoutMs;

    public RedisTimeoutException(String operation, long timeoutMs) {
        super(String.format("Redis %s operation timed out after %d ms", operation, timeoutMs));
        this.operation = operation;
        this.timeoutMs = timeoutMs;
    }

    public RedisTimeoutException(String operation, long timeoutMs, Throwable cause) {
        super(String.format("Redis %s operation timed out after %d ms", operation, timeoutMs), cause);
        this.operation = operation;
        this.timeoutMs = timeoutMs;
    }

    public String getOperation() {
        return operation;
    }

    public long getTimeoutMs() {
        return timeoutMs;
    }
}
