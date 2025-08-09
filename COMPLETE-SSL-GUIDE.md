# Complete 2-Way SSL Guide for Redis with Lettuce

## 🎯 **DIRECT ANSWERS TO YOUR QUESTIONS**

### ❓ **Question 1: Is username and password required for 2-way SSL?**
**Answer: NO** - For pure 2-way SSL authentication:
- ✅ Only `keystore.password` and `truststore.password` are required
- ❌ Redis `username` and `password` are NOT needed
- 🔐 Authentication happens through certificate exchange

### ❓ **Question 2: What file types for keystore and truststore?**
**Answer: PKCS12 format (`.p12` files) - recommended and configured in your app**
- ✅ **PKCS12** (`.p12`, `.pfx`) - Industry standard, cross-platform
- ⚠️ **JKS** (`.jks`) - Java-specific, legacy
- 🔧 **PEM** (`.pem`) - Requires code modification

### ❓ **Question 3: Are keystore.password and truststore.password enough?**
**Answer: YES** - These are the only passwords needed for 2-way SSL:
```properties
# SUFFICIENT for 2-way SSL
redis.ssl.keystore.password=changeit
redis.ssl.truststore.password=changeit

# NOT NEEDED for certificate-based auth
# redis.password=  (leave empty)
```

---

## 📋 **STEP-BY-STEP PROCUREMENT GUIDE**

### **Method 1: Automated Script (Recommended)**

**For Windows:**
```cmd
# Run the automated script
create-ssl-certs.bat
```

**For Linux/Mac:**
```bash
# Make executable and run
chmod +x create-ssl-certs.sh
./create-ssl-certs.sh
```

### **Method 2: Manual Step-by-Step**

#### **Step 1: Create Certificate Authority (CA)**
```bash
# Create directories
mkdir -p ssl-certs/{ca,server,client}
cd ssl-certs

# Generate CA private key (4096-bit for security)
openssl genrsa -out ca/ca-key.pem 4096

# Create self-signed CA certificate (365 days validity)
openssl req -new -x509 -days 365 -key ca/ca-key.pem -sha256 -out ca/ca-cert.pem \
  -subj "/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT/CN=Redis-CA"
```

#### **Step 2: Create Server Certificate (for Redis)**
```bash
# Generate server private key
openssl genrsa -out server/server-key.pem 4096

# Create certificate signing request
openssl req -subj "/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT/CN=redis-server" \
  -sha256 -new -key server/server-key.pem -out server/server.csr

# Create extensions file for Subject Alternative Names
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
openssl x509 -req -in server/server.csr -CA ca/ca-cert.pem -CAkey ca/ca-key.pem \
  -CAcreateserial -out server/server-cert.pem -days 365 \
  -extensions v3_req -extfile server/server-extensions.conf
```

#### **Step 3: Create Client Certificate (for Java Application)**
```bash
# Generate client private key
openssl genrsa -out client/client-key.pem 4096

# Create certificate signing request
openssl req -subj "/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT/CN=redis-client" \
  -sha256 -new -key client/client-key.pem -out client/client.csr

# Create extensions file for client authentication
cat > client/client-extensions.conf << EOF
authorityKeyIdentifier=keyid,issuer
basicConstraints=CA:FALSE
keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment
extendedKeyUsage = clientAuth
EOF

# Sign client certificate with CA
openssl x509 -req -in client/client.csr -CA ca/ca-cert.pem -CAkey ca/ca-key.pem \
  -CAcreateserial -out client/client-cert.pem -days 365 \
  -extensions v3_req -extfile client/client-extensions.conf
```

#### **Step 4: Create PKCS12 Keystores and Truststores**

**Client Keystore (contains your app's private key and certificate):**
```bash
openssl pkcs12 -export -in client/client-cert.pem -inkey client/client-key.pem \
  -out client/client-keystore.p12 -name "redis-client" -password pass:changeit
```

**Client Truststore (contains certificates you trust):**
```bash
# Import CA certificate (to trust server certificates signed by this CA)
keytool -import -file ca/ca-cert.pem -alias ca-cert \
  -keystore client/client-truststore.p12 -storetype PKCS12 \
  -storepass changeit -noprompt

# Optional: Import server certificate for additional verification
keytool -import -file server/server-cert.pem -alias server-cert \
  -keystore client/client-truststore.p12 -storetype PKCS12 \
  -storepass changeit -noprompt
```

#### **Step 5: Copy to Spring Boot Application**
```bash
# Create SSL directory in your project
mkdir -p src/main/resources/ssl

# Copy client keystores
cp client/client-keystore.p12 src/main/resources/ssl/
cp client/client-truststore.p12 src/main/resources/ssl/
```

---

## 🔐 **AUTHENTICATION MECHANISM DETAILS**

### **Certificate-Based Authentication Flow:**

1. **Client → Server**: "Hello, I want to connect"
2. **Server → Client**: Sends server certificate
3. **Client**: Verifies server certificate against truststore
4. **Server**: Requests client certificate (2-way SSL)
5. **Client → Server**: Sends client certificate from keystore
6. **Server**: Verifies client certificate against its truststore
7. **Connection**: Established if both certificates are valid

### **Password Purposes:**

| Password Type | Purpose | Required for 2-Way SSL |
|---------------|---------|------------------------|
| **Keystore Password** | Protects the `.p12` file containing private keys | ✅ YES |
| **Truststore Password** | Protects the `.p12` file containing trusted CAs | ✅ YES |
| **Private Key Password** | Additional protection for private key (optional) | ⚠️ Optional |
| **Redis AUTH Password** | Traditional Redis authentication | ❌ NO |

---

## ⚙️ **CONFIGURATION EXAMPLES**

### **Pure 2-Way SSL (Certificate Only)**
```properties
# Redis Connection
redis.host=localhost
redis.port=6380
redis.ssl.enabled=true

# Certificate Authentication (NO username/password)
redis.password=
redis.ssl.keystore.path=classpath:ssl/client-keystore.p12
redis.ssl.keystore.password=changeit
redis.ssl.truststore.path=classpath:ssl/client-truststore.p12
redis.ssl.truststore.password=changeit
```

### **Hybrid Authentication (Certificate + Password)**
```properties
# Redis Connection
redis.host=localhost
redis.port=6380
redis.ssl.enabled=true

# Both certificate AND password authentication
redis.password=your_redis_password
redis.ssl.keystore.path=classpath:ssl/client-keystore.p12
redis.ssl.keystore.password=changeit
redis.ssl.truststore.path=classpath:ssl/client-truststore.p12
redis.ssl.truststore.password=changeit
```

---

## 🛠️ **REDIS SERVER CONFIGURATION**

### **Redis SSL Configuration File (`redis-ssl.conf`):**
```conf
# Disable non-SSL port, enable SSL port
port 0
tls-port 6380
bind 127.0.0.1

# Server Certificate Configuration
tls-cert-file /path/to/ssl-certs/server/server-cert.pem
tls-key-file /path/to/ssl-certs/server/server-key.pem
tls-ca-cert-file /path/to/ssl-certs/ca/ca-cert.pem

# Enable 2-Way SSL (client certificate verification)
tls-auth-clients yes

# Protocol Configuration
tls-protocols "TLSv1.2 TLSv1.3"
tls-ciphers "ECDHE-RSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256"

# Logging
loglevel notice
```

### **Start Redis with SSL:**
```bash
redis-server /path/to/redis-ssl.conf
```

---

## 🧪 **TESTING AND VERIFICATION**

### **1. Verify Certificate Chain:**
```bash
# Check certificate validity
openssl verify -CAfile ca/ca-cert.pem client/client-cert.pem
openssl verify -CAfile ca/ca-cert.pem server/server-cert.pem
```

### **2. Test Keystore Access:**
```bash
# List keystore contents
keytool -list -v -keystore client/client-keystore.p12 -storetype PKCS12 -storepass changeit
keytool -list -v -keystore client/client-truststore.p12 -storetype PKCS12 -storepass changeit
```

### **3. Test Redis SSL Connection:**
```bash
# Test with Redis CLI
redis-cli --tls --cert client/client-cert.pem --key client/client-key.pem \
  --cacert ca/ca-cert.pem -h localhost -p 6380 ping
```

### **4. Test Spring Boot Application:**
```bash
# Start application
./gradlew bootRun

# Test REST endpoints
curl -X POST http://localhost:8080/api/redis/set \
  -H "Content-Type: application/json" \
  -d '{"key":"ssl-test","value":"working"}'

curl http://localhost:8080/api/redis/get/ssl-test
```

---

## 🔧 **TROUBLESHOOTING COMMON ISSUES**

### **Issue: SSLHandshakeException**
**Cause:** Certificate verification failed
**Solution:** Check CA certificate in truststore

### **Issue: FileNotFoundException**
**Cause:** Incorrect keystore path
**Solution:** Verify file exists in `src/main/resources/ssl/`

### **Issue: UnrecoverableKeyException**
**Cause:** Wrong keystore password
**Solution:** Verify password in `application.properties`

### **Issue: Connection Refused**
**Cause:** Redis not running on SSL port
**Solution:** Start Redis with SSL configuration

---

## 📊 **FILE STRUCTURE SUMMARY**

After running the setup scripts, you'll have:

```
your-project/
├── ssl-certs/
│   ├── ca/
│   │   ├── ca-cert.pem         # Certificate Authority
│   │   └── ca-key.pem          # CA Private Key
│   ├── server/
│   │   ├── server-cert.pem     # Redis Server Certificate
│   │   ├── server-key.pem      # Redis Server Private Key
│   │   └── server-keystore.p12 # Server Keystore
│   ├── client/
│   │   ├── client-cert.pem     # Client Certificate
│   │   ├── client-key.pem      # Client Private Key
│   │   ├── client-keystore.p12 # Client Keystore (for Java app)
│   │   └── client-truststore.p12 # Client Truststore (for Java app)
│   └── redis-ssl.conf          # Redis SSL Configuration
└── src/main/resources/ssl/
    ├── client-keystore.p12     # Copy for Spring Boot
    └── client-truststore.p12   # Copy for Spring Boot
```

---

## 🎯 **FINAL ANSWER SUMMARY**

1. **Username/Password Required?** NO - Only keystore/truststore passwords needed
2. **File Types?** PKCS12 (.p12) format - already configured in your application
3. **Sufficient Passwords?** YES - keystore.password and truststore.password are enough
4. **Procurement Method?** Use provided automated scripts or follow manual steps
5. **Authentication Mode?** Pure certificate-based (recommended) or hybrid with Redis password

Your Spring Boot application is already configured to support 2-way SSL. Just create the certificates using the provided scripts and enable SSL in your configuration!
