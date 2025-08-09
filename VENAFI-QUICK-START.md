# Venafi JKS Certificate - Quick Start Guide

## 🎯 **Your Scenario: Using Venafi JKS for Redis 2-Way SSL**

You have:
- ✅ Single JKS certificate from Venafi (includes private key)
- ✅ Keystore password
- ✅ Truststore password
- ✅ Working Spring Boot Redis application

## ⚡ **Quick Setup (3 Simple Steps)**

### **Step 1: Run Conversion Script**

**For Windows:**
```cmd
convert-venafi-jks.bat
```

**For Linux/Mac:**
```bash
chmod +x convert-venafi-jks.sh
./convert-venafi-jks.sh
```

The script will:
- Convert JKS → PKCS12 for Spring Boot
- Extract PEM files for Redis
- Create all necessary configurations
- Copy files to correct locations

### **Step 2: Update Application Properties**

Replace your current `application.properties` with the generated Venafi configuration:

```properties
# Use the generated configuration
cp application-venafi-ssl.properties src/main/resources/application.properties
```

Or manually update these key settings:

```properties
# Enable SSL and set port
redis.ssl.enabled=true
redis.port=6380

# Use converted Venafi keystores
redis.ssl.keystore.path=classpath:ssl/venafi-client-keystore.p12
redis.ssl.keystore.password=YOUR_KEYSTORE_PASSWORD
redis.ssl.truststore.path=classpath:ssl/venafi-truststore.p12
redis.ssl.truststore.password=YOUR_TRUSTSTORE_PASSWORD

# No Redis password needed for certificate auth
redis.password=
```

### **Step 3: Start and Test**

```bash
# 1. Start Redis with SSL
redis-server ssl-venafi/redis-venafi-ssl.conf

# 2. Start your application
./gradlew bootRun

# 3. Test the endpoints
curl -X POST http://localhost:8080/api/redis/set \
  -H "Content-Type: application/json" \
  -d '{"key":"venafi-test","value":"working"}'

curl http://localhost:8080/api/redis/get/venafi-test
```

## 🔧 **What the Conversion Does**

### **Input: Your Venafi JKS**
```
your-venafi-cert.jks
├── Certificate chain
├── Private key
└── CA certificates
```

### **Output: Redis-Compatible Files**
```
ssl-venafi/
├── client/
│   ├── venafi-client-keystore.p12    # For Spring Boot
│   └── venafi-truststore.p12         # For Spring Boot
├── server/
│   ├── venafi-server-cert.pem        # For Redis server
│   └── venafi-server-key.pem         # For Redis server
├── ca/
│   └── venafi-ca-chain.pem           # CA certificates
└── redis-venafi-ssl.conf             # Redis configuration

src/main/resources/ssl/               # Copied for Spring Boot
├── venafi-client-keystore.p12
└── venafi-truststore.p12
```

## 🔐 **Authentication Flow with Venafi Certificate**

```
1. Your Java App ←→ Redis Server
   Both use the SAME Venafi certificate
   (converted to appropriate formats)

2. Certificate serves dual purpose:
   ├── Server Authentication (Redis side)
   └── Client Authentication (Java side)

3. CA chain validates both:
   ├── Redis verifies Java client certificate
   └── Java verifies Redis server certificate
```

## ⚙️ **Key Configuration Changes**

### **Redis Configuration (auto-generated):**
```conf
# Uses PEM files extracted from your JKS
tls-cert-file /path/to/venafi-server-cert.pem
tls-key-file /path/to/venafi-server-key.pem
tls-ca-cert-file /path/to/venafi-ca-chain.pem
tls-auth-clients yes
```

### **Spring Boot Configuration (auto-generated):**
```properties
# Uses PKCS12 files converted from your JKS
redis.ssl.keystore.path=classpath:ssl/venafi-client-keystore.p12
redis.ssl.truststore.path=classpath:ssl/venafi-truststore.p12
```

### **Your Existing Code:**
✅ **No changes needed!** Your existing `RedisConfig.java`, `RedisService.java`, and `RedisController.java` work as-is.

## 🔍 **Verification Commands**

### **Check converted keystores:**
```bash
# Client keystore (for Spring Boot)
keytool -list -v -keystore src/main/resources/ssl/venafi-client-keystore.p12 \
  -storetype PKCS12 -storepass YOUR_PASSWORD

# Truststore
keytool -list -v -keystore src/main/resources/ssl/venafi-truststore.p12 \
  -storetype PKCS12 -storepass YOUR_PASSWORD
```

### **Check certificate details:**
```bash
# Certificate information
openssl x509 -in ssl-venafi/server/venafi-server-cert.pem -text -noout

# Key usage extensions (should include both serverAuth and clientAuth)
openssl x509 -in ssl-venafi/server/venafi-server-cert.pem -noout -text | grep -A 2 "Key Usage"
```

### **Test Redis connection:**
```bash
# Direct Redis CLI test
redis-cli --tls \
  --cert ssl-venafi/server/venafi-server-cert.pem \
  --key ssl-venafi/server/venafi-server-key.pem \
  --cacert ssl-venafi/ca/venafi-ca-chain.pem \
  -p 6380 ping
```

## 🚨 **Common Issues and Solutions**

### **Issue: "Certificate alias not found"**
**Solution:** List all aliases first:
```bash
keytool -list -keystore your-venafi-cert.jks -storepass YOUR_PASSWORD
```

### **Issue: "Key usage extensions missing"**
**Check:** Ensure your Venafi certificate has both `serverAuth` and `clientAuth`:
```bash
openssl x509 -in ssl-venafi/server/venafi-server-cert.pem -text -noout | grep "Extended Key Usage" -A 1
```

### **Issue: "Redis connection refused"**
**Check:** Ensure Redis is running on SSL port:
```bash
netstat -an | grep 6380
```

### **Issue: "Spring Boot SSL handshake failed"**
**Verify:** Check keystore passwords and file paths in application.properties

## 📋 **Advantages of Using Venafi Certificate**

✅ **Enterprise-grade security** - Venafi provides trusted certificates  
✅ **Single certificate** - Same cert for both server and client auth  
✅ **Certificate lifecycle management** - Venafi handles renewals  
✅ **Compliance** - Meets enterprise security standards  
✅ **Simplified management** - One certificate to manage instead of multiple  

## 🔄 **Certificate Renewal Process**

When your Venafi certificate expires:

1. **Get new JKS** from Venafi
2. **Run conversion script** again with new JKS
3. **Update passwords** if changed
4. **Restart services** with new certificates
5. **Test connectivity** to ensure everything works

## 📞 **Need Help?**

If you encounter issues:

1. **Check logs** - Enable DEBUG logging in application.properties
2. **Verify file paths** - Ensure all certificate files exist
3. **Test components** - Test Redis and Spring Boot separately
4. **Review conversion** - Check if conversion completed successfully

Your existing Spring Boot application architecture is already perfect for this setup - just run the conversion script and update the configuration paths!
