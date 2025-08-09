package com.example.redisapp.dto;

import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;
import com.fasterxml.jackson.annotation.JsonInclude;

@Data
@NoArgsConstructor
@AllArgsConstructor
@JsonInclude(JsonInclude.Include.NON_NULL)
public class KeyValueResponse {
    
    private String key;
    private String value;
    private boolean found;
    private String message;
    
    public static KeyValueResponse success(String key, String value) {
        return new KeyValueResponse(key, value, true, "Success");
    }
    
    public static KeyValueResponse notFound(String key) {
        return new KeyValueResponse(key, null, false, "Key not found");
    }
    
    public static KeyValueResponse stored(String key) {
        return new KeyValueResponse(key, null, true, "Key-value pair stored successfully");
    }
}
