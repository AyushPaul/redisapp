package com.example.redisapp.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@NoArgsConstructor
@AllArgsConstructor
public class KeyValueRequest {
    
    @NotBlank(message = "Key cannot be blank")
    private String key;
    
    @NotNull(message = "Value cannot be null")
    private String value;
    
    private Long ttl; // Time to live in seconds (optional)
}
