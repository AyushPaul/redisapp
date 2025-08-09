# SSL Certificate Setup Guide

## Step 1: Create Certificate Authority (CA)

```bash
# Create directory structure
mkdir -p ssl-certs/{ca,server,client}
cd ssl-certs

# Generate CA private key
openssl genrsa -out ca/ca-key.pem 4096

# Generate CA certificate (self-signed)
openssl req -new -x509 -days 365 -key ca/ca-key.pem -sha256 -out ca/ca-cert.pem -subj "/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT/CN=MyCA"
```

## Step 2: Create Server Certificate (for Redis)

```bash
# Generate server private key
openssl genrsa -out server/server-key.pem 4096

# Generate server certificate signing request (CSR)
openssl req -subj "/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT/CN=redis-server" -sha256 -new -key server/server-key.pem -out server/server.csr

# Create extensions file for server certificate
cat > server/server-extensions.conf << EOF
authorityKeyIdentifier=keyid,issuer
basicConstraints=CA:FALSE
keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment
subjectAltName = @alt_names

[alt_names]
DNS.1 = redis-server
DNS.2 = localhost
IP.1 = 127.0.0.1
IP.2 = ::1
EOF

# Sign server certificate with CA
openssl x509 -req -in server/server.csr -CA ca/ca-cert.pem -CAkey ca/ca-key.pem -CAcreateserial -out server/server-cert.pem -days 365 -extensions v3_req -extfile server/server-extensions.conf
```

## Step 3: Create Client Certificate (for Java Application)

```bash
# Generate client private key
openssl genrsa -out client/client-key.pem 4096

# Generate client certificate signing request (CSR)
openssl req -subj "/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT/CN=redis-client" -sha256 -new -key client/client-key.pem -out client/client.csr

# Create extensions file for client certificate
cat > client/client-extensions.conf << EOF
authorityKeyIdentifier=keyid,issuer
basicConstraints=CA:FALSE
keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment
extendedKeyUsage = clientAuth
EOF

# Sign client certificate with CA
openssl x509 -req -in client/client.csr -CA ca/ca-cert.pem -CAkey ca/ca-key.pem -CAcreateserial -out client/client-cert.pem -days 365 -extensions v3_req -extfile client/client-extensions.conf
```

## Step 4: Create Keystores and Truststores

### Create Client Keystore (PKCS12)
```bash
# Convert client certificate and key to PKCS12 format
openssl pkcs12 -export -in client/client-cert.pem -inkey client/client-key.pem -out client/client-keystore.p12 -name "redis-client" -password pass:changeit
```

### Create Client Truststore (PKCS12)
```bash
# Import CA certificate into truststore
keytool -import -file ca/ca-cert.pem -alias ca-cert -keystore client/client-truststore.p12 -storetype PKCS12 -storepass changeit -noprompt

# Import server certificate into truststore (optional, for verification)
keytool -import -file server/server-cert.pem -alias server-cert -keystore client/client-truststore.p12 -storetype PKCS12 -storepass changeit -noprompt
```

### Create Server Keystore (for Redis)
```bash
# Convert server certificate and key to PKCS12 format
openssl pkcs12 -export -in server/server-cert.pem -inkey server/server-key.pem -out server/server-keystore.p12 -name "redis-server" -password pass:changeit
```

### Create Server Truststore (for Redis)
```bash
# Import CA certificate into server truststore
keytool -import -file ca/ca-cert.pem -alias ca-cert -keystore server/server-truststore.p12 -storetype PKCS12 -storepass changeit -noprompt
```

## Step 5: Verify Certificates

```bash
# Verify client keystore
keytool -list -v -keystore client/client-keystore.p12 -storetype PKCS12 -storepass changeit

# Verify client truststore
keytool -list -v -keystore client/client-truststore.p12 -storetype PKCS12 -storepass changeit

# Verify certificate chain
openssl verify -CAfile ca/ca-cert.pem client/client-cert.pem
openssl verify -CAfile ca/ca-cert.pem server/server-cert.pem
```

## Step 6: Configure Redis Server

Create Redis configuration file `redis-ssl.conf`:

```conf
# Basic Redis configuration
port 0
tls-port 6380
bind 127.0.0.1

# TLS/SSL Configuration
tls-cert-file /path/to/ssl-certs/server/server-cert.pem
tls-key-file /path/to/ssl-certs/server/server-key.pem
tls-ca-cert-file /path/to/ssl-certs/ca/ca-cert.pem

# Client certificate verification (for 2-way SSL)
tls-auth-clients yes

# Protocol versions
tls-protocols "TLSv1.2 TLSv1.3"

# Cipher suites (optional)
tls-ciphers "ECDHE-RSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256"

# Logging
loglevel notice
logfile /var/log/redis/redis-ssl.log
```

Start Redis with SSL:
```bash
redis-server /path/to/redis-ssl.conf
```

## Step 7: Copy Files to Java Application

```bash
# Create SSL directory in your Spring Boot project
mkdir -p src/main/resources/ssl

# Copy client keystores to your application
cp client/client-keystore.p12 src/main/resources/ssl/
cp client/client-truststore.p12 src/main/resources/ssl/
```

## Step 8: Update Application Configuration

Update `application.properties`:
```properties
# Enable SSL
redis.ssl.enabled=true
redis.host=localhost
redis.port=6380

# SSL Keystores
redis.ssl.keystore.path=classpath:ssl/client-keystore.p12
redis.ssl.keystore.password=changeit
redis.ssl.truststore.path=classpath:ssl/client-truststore.p12
redis.ssl.truststore.password=changeit

# No Redis username/password needed for certificate-based auth
redis.password=
```

## Testing the Connection

### Test with Redis CLI
```bash
# Test SSL connection
redis-cli --tls --cert client/client-cert.pem --key client/client-key.pem --cacert ca/ca-cert.pem -p 6380 ping
```

### Test with your Spring Boot application
```bash
# Start your application
./gradlew bootRun

# Test the endpoints
curl -X POST http://localhost:8080/api/redis/set \
  -H "Content-Type: application/json" \
  -d '{"key":"test","value":"ssl-test"}'

curl http://localhost:8080/api/redis/get/test
```

## Security Best Practices

1. **Use strong passwords**: Change default passwords (`changeit`)
2. **Protect private keys**: Secure file permissions (600)
3. **Certificate rotation**: Set appropriate expiry dates
4. **Backup certificates**: Store securely
5. **Monitor certificate expiry**: Set up alerts

## File Permissions

```bash
# Set appropriate permissions
chmod 600 client/client-key.pem server/server-key.pem ca/ca-key.pem
chmod 644 client/client-cert.pem server/server-cert.pem ca/ca-cert.pem
chmod 600 client/client-keystore.p12 client/client-truststore.p12
```

## Troubleshooting

### Common Issues:
1. **Certificate verification failed**: Check CA certificate in truststore
2. **Connection refused**: Verify Redis is running on TLS port
3. **Keystore errors**: Verify file paths and passwords
4. **Hostname verification**: Ensure certificate CN matches hostname

### Debug Commands:
```bash
# Check certificate details
openssl x509 -in client/client-cert.pem -text -noout

# Test SSL connection
openssl s_client -connect localhost:6380 -cert client/client-cert.pem -key client/client-key.pem -CAfile ca/ca-cert.pem
```
