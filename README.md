# Reactive Redis Application

A comprehensive Spring WebFlux application that provides reactive Redis operations with 2-way SSL support using Lettuce client.

## Features

- **Reactive Redis Operations**: Non-blocking GET and SET operations using Spring WebFlux
- **2-Way SSL Support**: Configurable SSL/TLS encryption with client certificate authentication
- **Advanced Error Handling**: Custom exceptions with proper HTTP status mappings
- **Retry Mechanism**: Exponential backoff retry strategy for failed operations
- **Comprehensive Monitoring**: Actuator endpoints for health checks and metrics
- **Validation**: Request validation with detailed error responses

## API Endpoints

### Store Key-Value Pair
```http
POST /api/redis/set
Content-Type: application/json

{
  "key": "mykey",
  "value": "myvalue",
  "ttl": 3600
}
```

### Retrieve Value by Key
```http
GET /api/redis/get/{key}
```

### Check Key Existence
```http
GET /api/redis/exists/{key}
```

### Delete Key
```http
DELETE /api/redis/delete/{key}
```

### Set TTL for Key
```http
PUT /api/redis/expire/{key}/{seconds}
```

## Configuration

### Redis Connection
```properties
redis.host=localhost
redis.port=6379
redis.database=0
redis.password=your_password
redis.timeout=5000
```

### SSL Configuration (2-way SSL)
```properties
redis.ssl.enabled=true
redis.ssl.keystore.path=classpath:ssl/client-keystore.p12
redis.ssl.keystore.password=changeit
redis.ssl.truststore.path=classpath:ssl/client-truststore.p12
redis.ssl.truststore.password=changeit
```

### Retry Configuration
```properties
redis.retry.max-attempts=3
redis.retry.initial-delay=100
redis.retry.max-delay=2000
redis.operation.timeout=5000
```

## Running the Application

1. **Start Redis Server**:
   ```bash
   redis-server
   ```

2. **For SSL Setup** (optional):
   - Place your client keystore and truststore files in `src/main/resources/ssl/`
   - Set `redis.ssl.enabled=true` in application.properties

3. **Run the Application**:
   ```bash
   ./gradlew bootRun
   ```

4. **Access Health Check**:
   ```http
   GET http://localhost:8080/actuator/health
   ```

## Testing

### Store a Value
```bash
curl -X POST http://localhost:8080/api/redis/set \
  -H "Content-Type: application/json" \
  -d '{"key":"test","value":"hello world","ttl":300}'
```

### Retrieve a Value
```bash
curl http://localhost:8080/api/redis/get/test
```

## Architecture

- **Controller Layer**: Reactive REST endpoints with comprehensive error handling
- **Service Layer**: Business logic with retry mechanisms and exception handling
- **Configuration Layer**: Lettuce client configuration with SSL support
- **Exception Layer**: Custom exceptions for different error scenarios

## Error Handling

The application provides detailed error responses with appropriate HTTP status codes:
- `400 Bad Request`: Validation errors
- `404 Not Found`: Key not found
- `408 Request Timeout`: Operation timeout
- `500 Internal Server Error`: Redis operation failures
- `503 Service Unavailable`: Connection issues

## Monitoring

Access monitoring endpoints:
- Health: `/actuator/health`
- Metrics: `/actuator/metrics`
- Info: `/actuator/info`
