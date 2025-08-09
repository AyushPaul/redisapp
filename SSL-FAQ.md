# Redis 2-Way SSL Frequently Asked Questions

## 🔐 Authentication Mechanisms

### Q1: Do I need Redis username/password for 2-Way SSL?
**A: NO** - For pure certificate-based 2-Way SSL authentication:
- Only `keystore.password` and `truststore.password` are required
- These passwords protect the certificate files themselves
- Redis username/password (`redis.password`) is NOT needed
- Authentication happens through certificate exchange

### Q2: What's the difference between keystore password and Redis password?
**A:** They serve completely different purposes:

| Type | Purpose | Required for 2-Way SSL |
|------|---------|------------------------|
| **Keystore Password** | Protects the `.p12` file containing your certificates | ✅ YES |
| **Truststore Password** | Protects the `.p12` file containing trusted CAs | ✅ YES |
| **Redis Password** | Traditional Redis AUTH command | ❌ NO (unless hybrid auth) |

### Q3: Can I use both certificates AND Redis password?
**A: YES** - This is called "hybrid authentication":
```properties
# Enable both certificate and password authentication
redis.ssl.enabled=true
redis.ssl.keystore.path=classpath:ssl/client-keystore.p12
redis.ssl.keystore.password=changeit
redis.ssl.truststore.path=classpath:ssl/client-truststore.p12
redis.ssl.truststore.password=changeit
redis.password=your_redis_password  # Additional password auth
```

## 📁 File Types and Formats

### Q4: What file types are supported?
**A:** Multiple formats are supported:

| Format | Extension | Description | Recommended |
|--------|-----------|-------------|-------------|
| **PKCS12** | `.p12`, `.pfx` | Industry standard, cross-platform | ✅ YES |
| **JKS** | `.jks` | Java KeyStore format | ⚠️ Java-specific |
| **PEM** | `.pem` | Text-based, human-readable | 🔧 Requires conversion |

### Q5: Why is PKCS12 recommended?
**A:** PKCS12 format offers several advantages:
- **Cross-platform compatibility**
- **Industry standard**
- **Supports both certificates and private keys in one file**
- **Better security than JKS**
- **Supported by all modern SSL libraries**

### Q6: Can I use PEM files directly?
**A:** Our current configuration uses PKCS12, but you can modify the config to support PEM:
```java
// In RedisConfig.java, you would need to modify SSL options
if (!keystorePath.isEmpty()) {
    // For PEM files, you'd load them differently
    sslOptionsBuilder.keyManager(new File(certPath), new File(keyPath), keyPassword);
}
```

## 🔧 Certificate Management

### Q7: How do I convert between formats?
**A:** Common conversions:

**PEM to PKCS12:**
```bash
# Convert certificate + key to PKCS12
openssl pkcs12 -export -in cert.pem -inkey key.pem -out keystore.p12 -name "alias"
```

**JKS to PKCS12:**
```bash
# Convert JKS to PKCS12
keytool -importkeystore -srckeystore keystore.jks -destkeystore keystore.p12 -deststoretype PKCS12
```

**PKCS12 to PEM:**
```bash
# Extract certificate
openssl pkcs12 -in keystore.p12 -clcerts -nokeys -out cert.pem
# Extract private key
openssl pkcs12 -in keystore.p12 -nocerts -nodes -out key.pem
```

### Q8: How do I verify my certificates?
**A:** Use these commands:

```bash
# Check keystore contents
keytool -list -v -keystore client-keystore.p12 -storetype PKCS12

# Verify certificate chain
openssl verify -CAfile ca-cert.pem client-cert.pem

# Check certificate expiry
openssl x509 -in client-cert.pem -text -noout | grep "Not After"

# Test SSL connection
openssl s_client -connect localhost:6380 -cert client-cert.pem -key client-key.pem
```

## 🛡️ Security Best Practices

### Q9: What passwords should I use in production?
**A:** Never use default passwords in production:

```properties
# DON'T use in production
redis.ssl.keystore.password=changeit
redis.ssl.truststore.password=changeit

# DO use strong passwords
redis.ssl.keystore.password=${KEYSTORE_PASSWORD}
redis.ssl.truststore.password=${TRUSTSTORE_PASSWORD}
```

### Q10: How do I manage certificate rotation?
**A:** Plan for certificate lifecycle:

1. **Monitor expiry dates**
2. **Create new certificates before expiry**
3. **Update keystores/truststores**
4. **Rolling restart of services**
5. **Verify connectivity**

### Q11: Where should I store certificates?
**A:** Storage recommendations:

| Environment | Storage Location | Security |
|-------------|------------------|----------|
| **Development** | `src/main/resources/ssl/` | Basic file permissions |
| **Production** | External secret management | Encrypted at rest |
| **Docker** | Mounted volumes or secrets | Container security |
| **Cloud** | Key management services | Cloud-native security |

## 🐳 Docker and Cloud Deployment

### Q12: How do I use SSL certificates with Docker?
**A:** Several approaches:

**Option 1: Mount certificates as volumes**
```dockerfile
# Dockerfile
COPY ssl/ /app/ssl/

# docker-compose.yml
volumes:
  - ./ssl:/app/ssl:ro
```

**Option 2: Use Docker secrets**
```yaml
# docker-compose.yml
secrets:
  client_keystore:
    file: ./ssl/client-keystore.p12
  client_truststore:
    file: ./ssl/client-truststore.p12

services:
  app:
    secrets:
      - client_keystore
      - client_truststore
```

### Q13: How do I handle SSL in Kubernetes?
**A:** Use Kubernetes secrets:

```bash
# Create secret from files
kubectl create secret generic redis-ssl-certs \
  --from-file=client-keystore.p12 \
  --from-file=client-truststore.p12

# Mount in deployment
apiVersion: apps/v1
kind: Deployment
spec:
  template:
    spec:
      containers:
      - name: app
        volumeMounts:
        - name: ssl-certs
          mountPath: /app/ssl
          readOnly: true
      volumes:
      - name: ssl-certs
        secret:
          secretName: redis-ssl-certs
```

## 🔍 Troubleshooting

### Q14: Common SSL connection errors and solutions

| Error | Cause | Solution |
|-------|--------|----------|
| `SSLHandshakeException` | Certificate verification failed | Check CA in truststore |
| `FileNotFoundException` | Keystore path incorrect | Verify file path and classpath |
| `UnrecoverableKeyException` | Wrong keystore password | Check password configuration |
| `CertificateException` | Invalid or expired certificate | Regenerate certificates |
| `ConnectException` | Redis not running on SSL port | Check Redis SSL configuration |

### Q15: How do I debug SSL issues?
**A:** Enable detailed logging:

```properties
# Enable SSL debug logging
logging.level.io.lettuce.core.protocol.ConnectionWatchdog=DEBUG
logging.level.io.netty.handler.ssl=DEBUG

# JVM SSL debug (add to JVM args)
-Djavax.net.debug=ssl:handshake:verbose
```

### Q16: How do I test the SSL connection manually?
**A:** Use command-line tools:

```bash
# Test with Redis CLI
redis-cli --tls \
  --cert client-cert.pem \
  --key client-key.pem \
  --cacert ca-cert.pem \
  -h localhost -p 6380 ping

# Test with OpenSSL
openssl s_client -connect localhost:6380 \
  -cert client-cert.pem \
  -key client-key.pem \
  -CAfile ca-cert.pem

# Test with curl (if Redis has HTTP interface)
curl --cert client-cert.pem \
     --key client-key.pem \
     --cacert ca-cert.pem \
     https://localhost:6380/
```

## 📊 Performance Considerations

### Q17: Does SSL impact performance?
**A:** SSL adds computational overhead:
- **CPU usage**: 5-15% increase for encryption/decryption
- **Latency**: 1-5ms additional per operation
- **Memory**: Slightly higher for SSL buffers

**Mitigation strategies:**
- Use connection pooling
- Enable SSL session resumption
- Use hardware acceleration if available
- Monitor performance metrics

### Q18: How do I optimize SSL performance?
**A:** Configuration optimizations:

```properties
# Connection pooling
spring.reactor.netty.pool.max-connections=500
spring.reactor.netty.pool.max-idle-time=30s

# Lettuce connection pooling
redis.lettuce.pool.max-active=8
redis.lettuce.pool.max-idle=8
redis.lettuce.pool.min-idle=0

# Timeout optimizations
redis.timeout=3000
redis.operation.timeout=3000
```

This FAQ covers the most common questions about 2-Way SSL setup with Redis. For additional support, refer to the comprehensive setup guide and troubleshooting documentation.
