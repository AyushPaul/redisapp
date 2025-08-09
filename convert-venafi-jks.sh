#!/bin/bash

# Venafi JKS Certificate Conversion Script
# Converts Venafi JKS certificate for use with Redis 2-Way SSL

set -e  # Exit on any error

echo "🔐 Converting Venafi JKS Certificate for Redis 2-Way SSL..."

# Function to prompt for user input
prompt_for_input() {
    local prompt="$1"
    local var_name="$2"
    local is_password="$3"
    
    if [ "$is_password" = "true" ]; then
        echo -n "$prompt: "
        read -s value
        echo
    else
        echo -n "$prompt: "
        read value
    fi
    
    eval "$var_name='$value'"
}

# Get required information from user
echo "📋 Please provide the following information:"
echo ""

prompt_for_input "Path to your Venafi JKS file" "JKS_FILE" "false"
prompt_for_input "JKS keystore password" "KEYSTORE_PASSWORD" "true"
prompt_for_input "JKS truststore password (if different, or press Enter for same)" "TRUSTSTORE_PASSWORD" "true"

# Use keystore password for truststore if not specified
if [ -z "$TRUSTSTORE_PASSWORD" ]; then
    TRUSTSTORE_PASSWORD="$KEYSTORE_PASSWORD"
fi

# Validate JKS file exists
if [ ! -f "$JKS_FILE" ]; then
    echo "❌ Error: JKS file '$JKS_FILE' not found!"
    exit 1
fi

echo ""
echo "🔍 Analyzing JKS certificate..."

# List certificate aliases to help user identify the correct one
echo "Certificates found in JKS:"
keytool -list -keystore "$JKS_FILE" -storepass "$KEYSTORE_PASSWORD" 2>/dev/null | grep "Alias name:"

echo ""
prompt_for_input "Certificate alias name (from above list)" "CERT_ALIAS" "false"

# Verify the alias exists
if ! keytool -list -keystore "$JKS_FILE" -storepass "$KEYSTORE_PASSWORD" -alias "$CERT_ALIAS" >/dev/null 2>&1; then
    echo "❌ Error: Certificate alias '$CERT_ALIAS' not found in JKS file!"
    exit 1
fi

echo ""
echo "✅ Certificate alias '$CERT_ALIAS' found!"

# Create directory structure
echo "📁 Creating directory structure..."
mkdir -p ssl-venafi/{client,server,ca,temp}

echo "1️⃣  Converting JKS to PKCS12 for Spring Boot..."

# Convert JKS to PKCS12 for client keystore
keytool -importkeystore \
  -srckeystore "$JKS_FILE" \
  -srcstoretype JKS \
  -srcstorepass "$KEYSTORE_PASSWORD" \
  -srcalias "$CERT_ALIAS" \
  -destkeystore ssl-venafi/client/venafi-client-keystore.p12 \
  -deststoretype PKCS12 \
  -deststorepass "$KEYSTORE_PASSWORD" \
  -destalias venafi-client

echo "2️⃣  Extracting certificate for Redis server..."

# Export certificate to PEM format
keytool -exportcert -keystore "$JKS_FILE" \
  -storepass "$KEYSTORE_PASSWORD" \
  -alias "$CERT_ALIAS" \
  -rfc -file ssl-venafi/server/venafi-server-cert.pem

echo "3️⃣  Extracting private key for Redis server..."

# Create temporary PKCS12 for key extraction
keytool -importkeystore \
  -srckeystore "$JKS_FILE" \
  -srcstoretype JKS \
  -srcstorepass "$KEYSTORE_PASSWORD" \
  -srcalias "$CERT_ALIAS" \
  -destkeystore ssl-venafi/temp/temp-venafi.p12 \
  -deststoretype PKCS12 \
  -deststorepass "$KEYSTORE_PASSWORD"

# Extract private key from PKCS12 to PEM
openssl pkcs12 -in ssl-venafi/temp/temp-venafi.p12 -nocerts -nodes \
  -passin pass:"$KEYSTORE_PASSWORD" \
  -out ssl-venafi/server/venafi-server-key.pem

echo "4️⃣  Extracting CA certificates..."

# Extract CA certificates (certificate chain)
openssl pkcs12 -in ssl-venafi/temp/temp-venafi.p12 -cacerts -nokeys \
  -passin pass:"$KEYSTORE_PASSWORD" \
  -out ssl-venafi/ca/venafi-ca-chain.pem 2>/dev/null || {
    echo "   ⚠️  No CA certificates found in chain, using self-signed approach..."
    cp ssl-venafi/server/venafi-server-cert.pem ssl-venafi/ca/venafi-ca-chain.pem
}

# Clean up temp files
rm -f ssl-venafi/temp/temp-venafi.p12

echo "5️⃣  Creating truststore for Spring Boot..."

# Create truststore with CA certificates
keytool -import -file ssl-venafi/ca/venafi-ca-chain.pem \
  -alias venafi-ca \
  -keystore ssl-venafi/client/venafi-truststore.p12 \
  -storetype PKCS12 \
  -storepass "$TRUSTSTORE_PASSWORD" \
  -noprompt

echo "6️⃣  Creating Redis SSL configuration..."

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

echo "7️⃣  Creating Spring Boot SSL directory..."

# Create SSL directory in Spring Boot project
mkdir -p src/main/resources/ssl

# Copy keystores to Spring Boot resources
cp ssl-venafi/client/venafi-client-keystore.p12 src/main/resources/ssl/
cp ssl-venafi/client/venafi-truststore.p12 src/main/resources/ssl/

echo "8️⃣  Creating application properties template..."

# Create application properties template
cat > application-venafi-ssl.properties << EOF
# Spring Boot Redis Application - Venafi SSL Configuration

spring.application.name=redisapp

# Server Configuration
server.port=8080

# Redis SSL Configuration using Venafi certificate
redis.host=localhost
redis.port=6380
redis.database=0
redis.ssl.enabled=true

# Venafi Certificate Configuration
redis.ssl.keystore.path=classpath:ssl/venafi-client-keystore.p12
redis.ssl.keystore.password=$KEYSTORE_PASSWORD
redis.ssl.truststore.path=classpath:ssl/venafi-truststore.p12
redis.ssl.truststore.password=$TRUSTSTORE_PASSWORD

# No Redis password needed for certificate-based auth
redis.password=

# Connection timeout
redis.timeout=5000

# Redis Retry Configuration
redis.retry.max-attempts=3
redis.retry.initial-delay=100
redis.retry.max-delay=2000
redis.operation.timeout=5000

# Logging Configuration
logging.level.com.example.redisapp=DEBUG
logging.level.io.lettuce=DEBUG

# Actuator endpoints
management.endpoints.web.exposure.include=health,info,metrics
management.endpoint.health.show-details=always
EOF

echo "9️⃣  Verifying certificate conversion..."

echo "   ✅ Checking client keystore..."
keytool -list -keystore ssl-venafi/client/venafi-client-keystore.p12 \
  -storetype PKCS12 -storepass "$KEYSTORE_PASSWORD" | head -10

echo "   ✅ Checking truststore..."
keytool -list -keystore ssl-venafi/client/venafi-truststore.p12 \
  -storetype PKCS12 -storepass "$TRUSTSTORE_PASSWORD" | head -10

echo "   ✅ Checking certificate details..."
openssl x509 -in ssl-venafi/server/venafi-server-cert.pem -noout -subject -issuer -dates

echo "   ✅ Checking key usage extensions..."
openssl x509 -in ssl-venafi/server/venafi-server-cert.pem -noout -text | grep -A 2 "Key Usage"

# Clean up temp directory
rmdir ssl-venafi/temp 2>/dev/null || true

echo ""
echo "🎉 Venafi JKS certificate conversion completed successfully!"
echo ""
echo "📋 Created files:"
echo "   Client Keystore: ssl-venafi/client/venafi-client-keystore.p12"
echo "   Client Truststore: ssl-venafi/client/venafi-truststore.p12"
echo "   Server Certificate: ssl-venafi/server/venafi-server-cert.pem"
echo "   Server Private Key: ssl-venafi/server/venafi-server-key.pem"
echo "   CA Chain: ssl-venafi/ca/venafi-ca-chain.pem"
echo "   Redis Config: ssl-venafi/redis-venafi-ssl.conf"
echo "   Spring Boot Config: application-venafi-ssl.properties"
echo ""
echo "📁 Spring Boot files copied to:"
echo "   src/main/resources/ssl/venafi-client-keystore.p12"
echo "   src/main/resources/ssl/venafi-truststore.p12"
echo ""
echo "🚀 Next steps:"
echo "   1. Start Redis with SSL:"
echo "      redis-server ssl-venafi/redis-venafi-ssl.conf"
echo ""
echo "   2. Update your application.properties with Venafi settings:"
echo "      cp application-venafi-ssl.properties src/main/resources/application.properties"
echo ""
echo "   3. Test the setup:"
echo "      ./gradlew bootRun"
echo ""
echo "   4. Verify connection:"
echo "      curl -X POST http://localhost:8080/api/redis/set \\"
echo "        -H 'Content-Type: application/json' \\"
echo "        -d '{\"key\":\"venafi-test\",\"value\":\"working\"}'"
echo ""
echo "📋 Certificate Information:"
echo "   Source: $JKS_FILE"
echo "   Alias: $CERT_ALIAS"
echo "   Format: Converted from JKS to PKCS12"
echo ""
echo "⚠️  Security Notes:"
echo "   - Keep your JKS file secure"
echo "   - Monitor certificate expiry dates"
echo "   - Plan for certificate renewal"
echo "   - Use strong passwords in production"
