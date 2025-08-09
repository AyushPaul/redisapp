package com.example.redisapp.dto;

import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;
import com.fasterxml.jackson.annotation.JsonInclude;

import java.time.LocalDateTime;

@Data
@NoArgsConstructor
@AllArgsConstructor
@JsonInclude(JsonInclude.Include.NON_NULL)
public class ErrorResponse {
    
    private String error;
    private String message;
    private String path;
    private int status;
    private LocalDateTime timestamp;
    private String operation;
    private String key;
    
    public static ErrorResponse of(String error, String message, String path, int status) {
        return new ErrorResponse(error, message, path, status, LocalDateTime.now(), null, null);
    }
    
    public static ErrorResponse of(String error, String message, String path, int status, String operation, String key) {
        return new ErrorResponse(error, message, path, status, LocalDateTime.now(), operation, key);
    }
}
