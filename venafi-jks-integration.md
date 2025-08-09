# Using Venafi JKS Certificate for Redis 2-Way SSL

## 🎯 **Scenario**
- You have: Single JKS certificate from Venafi (includes private key)
- You know: Both keystore and truststore passwords
- You need: Configure Redis 2-way SSL with this certificate

## 🔍 **Step 1: Analyze Your JKS Certificate**

First, let's examine what's in your Venafi JKS file:

```bash
# List contents of your JKS file
keytool -list -v -keystore your-venafi-cert.jks -storepass YOUR_KEYSTORE_PASSWORD

# Check for:
# 1. Certificate alias name
# 2. Certificate chain length
# 3. Key usage extensions
# 4. Validity dates
```

**Expected output will show:**
- Certificate alias (e.g., "venafi-cert", "1", etc.)
- Certificate chain (your cert + intermediate CAs + root CA)
- Key usage extensions (should include both serverAuth and clientAuth for dual use)

## 🔄 **Step 2: Convert JKS to PKCS12 (for Spring Boot)**

Your Spring Boot app is configured for PKCS12, so convert the JKS:

```bash
# Convert JKS to PKCS12
keytool -importkeystore \
  -srckeystore your-venafi-cert.jks \
  -srcstoretype JKS \
  -srcstorepass YOUR_KEYSTORE_PASSWORD \
  -destkeystore venafi-client-keystore.p12 \
  -deststoretype PKCS12 \
  -deststorepass YOUR_KEYSTORE_PASSWORD \
  -srcalias YOUR_CERT_ALIAS \
  -destalias venafi-client
```

## 🗂️ **Step 3: Extract Components for Redis**

Redis needs PEM format files, so extract from your JKS:

### **Extract the certificate:**
```bash
# Export certificate to PEM format
keytool -exportcert -keystore your-venafi-cert.jks \
  -storepass YOUR_KEYSTORE_PASSWORD \
  -alias YOUR_CERT_ALIAS \
  -rfc -file venafi-server-cert.pem
```

### **Extract the private key:**
```bash
# First convert JKS to PKCS12 if not done already
keytool -importkeystore \
  -srckeystore your-venafi-cert.jks \
  -srcstoretype JKS \
  -srcstorepass YOUR_KEYSTORE_PASSWORD \
  -destkeystore temp-venafi.p12 \
  -deststoretype PKCS12 \
  -deststorepass YOUR_KEYSTORE_PASSWORD

# Extract private key from PKCS12 to PEM
openssl pkcs12 -in temp-venafi.p12 -nocerts -nodes \
  -passin pass:YOUR_KEYSTORE_PASSWORD \
  -out venafi-server-key.pem

# Clean up temporary file
rm temp-venafi.p12
```

### **Extract CA certificates:**
```bash
# Export the full certificate chain
keytool -exportcert -keystore your-venafi-cert.jks \
  -storepass YOUR_KEYSTORE_PASSWORD \
  -alias YOUR_CERT_ALIAS \
  -rfc -file venafi-full-chain.pem

# If you need to separate individual CA certificates:
# Split the chain manually or use this approach:
openssl pkcs12 -in your-converted.p12 -cacerts -nokeys \
  -passin pass:YOUR_KEYSTORE_PASSWORD \
  -out venafi-ca-chain.pem
```

## 🏗️ **Step 4: Create Directory Structure**

```bash
# Create organized directory structure
mkdir -p ssl-venafi/{client,server,ca}

# Move files to appropriate locations
mv venafi-client-keystore.p12 ssl-venafi/client/
mv venafi-server-cert.pem ssl-venafi/server/
mv venafi-server-key.pem ssl-venafi/server/
mv venafi-ca-chain.pem ssl-venafi/ca/
```

## 🎛️ **Step 5: Configure Spring Boot Application**

Update your `application.properties`:

```properties
# Redis SSL Configuration using Venafi certificate
redis.ssl.enabled=true
redis.host=localhost
redis.port=6380

# Use converted Venafi keystore
redis.ssl.keystore.path=classpath:ssl/venafi-client-keystore.p12
redis.ssl.keystore.password=YOUR_KEYSTORE_PASSWORD

# Create truststore with Venafi CA chain
redis.ssl.truststore.path=classpath:ssl/venafi-truststore.p12
redis.ssl.truststore.password=YOUR_TRUSTSTORE_PASSWORD

# No Redis password needed for certificate auth
redis.password=
```

## 🔧 **Step 6: Create Truststore for Your Application**

```bash
# Create truststore with Venafi CA certificates
keytool -import -file ssl-venafi/ca/venafi-ca-chain.pem \
  -alias venafi-ca \
  -keystore ssl-venafi/client/venafi-truststore.p12 \
  -storetype PKCS12 \
  -storepass YOUR_TRUSTSTORE_PASSWORD \
  -noprompt

# If you have multiple CAs in the chain, import each:
# Split venafi-ca-chain.pem into individual CA files first
# Then import each CA with unique aliases
```

## ⚙️ **Step 7: Configure Redis Server**

Create Redis SSL configuration:

```bash
# Create Redis configuration file
cat > ssl-venafi/redis-venafi-ssl.conf << EOF
# Redis SSL Configuration with Venafi certificate

# Disable non-SSL port, enable SSL port
port 0
tls-port 6380
bind 127.0.0.1

# Venafi Server Certificate Configuration
tls-cert-file $(pwd)/ssl-venafi/server/venafi-server-cert.pem
tls-key-file $(pwd)/ssl-venafi/server/venafi-server-key.pem
tls-ca-cert-file $(pwd)/ssl-venafi/ca/venafi-ca-chain.pem

# Enable client certificate verification (2-way SSL)
tls-auth-clients yes

# Protocol configuration
tls-protocols "TLSv1.2 TLSv1.3"
tls-ciphers "ECDHE-RSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256"

# Logging
loglevel notice
EOF
```

## 📁 **Step 8: Copy Files to Spring Boot Resources**

```bash
# Create SSL directory in your Spring Boot project
mkdir -p src/main/resources/ssl

# Copy the converted keystores
cp ssl-venafi/client/venafi-client-keystore.p12 src/main/resources/ssl/
cp ssl-venafi/client/venafi-truststore.p12 src/main/resources/ssl/
```

## 🧪 **Step 9: Verification and Testing**

### **Verify certificate contents:**
```bash
# Check converted keystore
keytool -list -v -keystore src/main/resources/ssl/venafi-client-keystore.p12 \
  -storetype PKCS12 -storepass YOUR_KEYSTORE_PASSWORD

# Check truststore
keytool -list -v -keystore src/main/resources/ssl/venafi-truststore.p12 \
  -storetype PKCS12 -storepass YOUR_TRUSTSTORE_PASSWORD

# Verify PEM certificate
openssl x509 -in ssl-venafi/server/venafi-server-cert.pem -text -noout
```

### **Test Redis SSL connection:**
```bash
# Start Redis with Venafi SSL configuration
redis-server ssl-venafi/redis-venafi-ssl.conf

# Test connection with Redis CLI
redis-cli --tls \
  --cert ssl-venafi/server/venafi-server-cert.pem \
  --key ssl-venafi/server/venafi-server-key.pem \
  --cacert ssl-venafi/ca/venafi-ca-chain.pem \
  -p 6380 ping
```

### **Test Spring Boot application:**
```bash
# Start your application
./gradlew bootRun

# Test the endpoints
curl -X POST http://localhost:8080/api/redis/set \
  -H "Content-Type: application/json" \
  -d '{"key":"venafi-test","value":"working"}'

curl http://localhost:8080/api/redis/get/venafi-test
```

## ⚠️ **Important Considerations**

### **Certificate Extensions:**
Your Venafi certificate should have:
- `serverAuth` - for Redis server authentication
- `clientAuth` - for Java client authentication
- Subject Alternative Names (SANs) for hostnames

### **Certificate Chain:**
- Venafi certificates typically include full chain
- Extract root CA and intermediate CAs for truststore
- Ensure complete chain of trust

### **Security Notes:**
- Keep your JKS file secure
- Use strong passwords
- Monitor certificate expiry dates
- Plan for certificate renewal process

## 🔄 **Alternative: Using JKS Directly (Less Recommended)**

If you must use JKS format directly in Spring Boot:

```java
// Modify RedisConfig.java to support JKS
// This requires code changes in your SSL configuration
@Value("${redis.ssl.keystore.type:PKCS12}")
private String keystoreType;

// In LettuceConnectionFactory configuration:
if ("JKS".equals(keystoreType)) {
    // Configure for JKS format
    // Note: This requires additional SSL context configuration
}
```

## 📋 **File Structure After Setup**

```
your-project/
├── ssl-venafi/
│   ├── client/
│   │   ├── venafi-client-keystore.p12
│   │   └── venafi-truststore.p12
│   ├── server/
│   │   ├── venafi-server-cert.pem
│   │   └── venafi-server-key.pem
│   ├── ca/
│   │   └── venafi-ca-chain.pem
│   └── redis-venafi-ssl.conf
├── src/main/resources/ssl/
│   ├── venafi-client-keystore.p12
│   └── venafi-truststore.p12
└── your-venafi-cert.jks (original)
```

## 🎯 **Summary**

1. **Convert JKS → PKCS12** for Spring Boot compatibility
2. **Extract PEM files** for Redis server configuration
3. **Create truststore** with Venafi CA chain
4. **Configure both** Spring Boot and Redis
5. **Test thoroughly** before production use

Your existing Spring Boot configuration will work with minimal changes - just update the keystore/truststore paths and passwords!
