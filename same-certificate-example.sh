#!/bin/bash

# Example Script: Using SAME Certificate for Both Client and Server
# WARNING: This is NOT RECOMMENDED for production use
# This is for educational purposes to show how it COULD be done

echo "⚠️  WARNING: Creating SAME certificate for both client and server"
echo "🚨 This is NOT RECOMMENDED for production use!"
echo "📚 This is for educational/testing purposes only"
echo ""

# Configuration
CA_SUBJECT="/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT Department/CN=Redis-CA"
SHARED_SUBJECT="/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT Department/CN=redis-shared"
KEYSTORE_PASSWORD="changeit"
CERT_DAYS=365

# Create directory structure
echo "📁 Creating directory structure..."
mkdir -p ssl-certs-shared/{ca,shared}
cd ssl-certs-shared

echo "1️⃣  Creating Certificate Authority (CA)..."
# Generate CA private key
openssl genrsa -out ca/ca-key.pem 4096

# Generate CA certificate (self-signed)
openssl req -new -x509 -days $CERT_DAYS -key ca/ca-key.pem -sha256 -out ca/ca-cert.pem -subj "$CA_SUBJECT"

echo "2️⃣  Creating SHARED Certificate (for BOTH Redis server AND Java client)..."
# Generate shared private key
openssl genrsa -out shared/shared-key.pem 4096

# Generate shared certificate signing request (CSR)
openssl req -subj "$SHARED_SUBJECT" -sha256 -new -key shared/shared-key.pem -out shared/shared.csr

# Create extensions file for DUAL-PURPOSE certificate
cat > shared/shared-extensions.conf << EOF
authorityKeyIdentifier=keyid,issuer
basicConstraints=CA:FALSE
keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment
extendedKeyUsage = serverAuth, clientAuth
subjectAltName = @alt_names

[alt_names]
DNS.1 = redis-server
DNS.2 = redis-shared
DNS.3 = localhost
DNS.4 = redis.local
IP.1 = 127.0.0.1
IP.2 = ::1
EOF

# Sign shared certificate with CA (BOTH server and client capabilities)
openssl x509 -req -in shared/shared.csr -CA ca/ca-cert.pem -CAkey ca/ca-key.pem -CAcreateserial -out shared/shared-cert.pem -days $CERT_DAYS -extensions v3_req -extfile shared/shared-extensions.conf

echo "3️⃣  Creating Keystores for BOTH server and client..."

# Create Server Keystore (uses SHARED certificate)
echo "   📦 Creating server keystore with shared certificate..."
openssl pkcs12 -export -in shared/shared-cert.pem -inkey shared/shared-key.pem -out shared/server-keystore.p12 -name "redis-server" -password pass:$KEYSTORE_PASSWORD

# Create Client Keystore (uses SAME SHARED certificate)
echo "   📦 Creating client keystore with shared certificate..."
openssl pkcs12 -export -in shared/shared-cert.pem -inkey shared/shared-key.pem -out shared/client-keystore.p12 -name "redis-client" -password pass:$KEYSTORE_PASSWORD

# Create Truststores (same for both)
echo "   📦 Creating truststores..."
keytool -import -file ca/ca-cert.pem -alias ca-cert -keystore shared/server-truststore.p12 -storetype PKCS12 -storepass $KEYSTORE_PASSWORD -noprompt
keytool -import -file ca/ca-cert.pem -alias ca-cert -keystore shared/client-truststore.p12 -storetype PKCS12 -storepass $KEYSTORE_PASSWORD -noprompt

echo "4️⃣  Verifying shared certificate capabilities..."
echo "   ✅ Checking certificate extensions..."
openssl x509 -in shared/shared-cert.pem -text -noout | grep -A 5 "Extended Key Usage"
openssl x509 -in shared/shared-cert.pem -text -noout | grep -A 10 "Subject Alternative Name"

echo "5️⃣  Creating Redis configuration for shared certificate..."
cat > redis-ssl-shared.conf << EOF
# Redis SSL Configuration using SHARED certificate
# WARNING: Not recommended for production!

# Disable non-SSL port, enable SSL port
port 0
tls-port 6380
bind 127.0.0.1

# SHARED Certificate Configuration (same cert for server identity)
tls-cert-file $(pwd)/shared/shared-cert.pem
tls-key-file $(pwd)/shared/shared-key.pem
tls-ca-cert-file $(pwd)/ca/ca-cert.pem

# Enable client certificate verification (2-way SSL)
tls-auth-clients yes

# Protocol configuration
tls-protocols "TLSv1.2 TLSv1.3"
tls-ciphers "ECDHE-RSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256"

# Logging
loglevel notice
EOF

echo "6️⃣  Creating Spring Boot configuration example..."
cat > application-shared-ssl.properties << EOF
# Spring Boot configuration using SHARED certificate
# WARNING: Not recommended for production!

spring.application.name=redisapp-shared-ssl

# Redis SSL Configuration
redis.host=localhost
redis.port=6380
redis.ssl.enabled=true

# SHARED Certificate (same for client authentication)
redis.ssl.keystore.path=classpath:ssl/client-keystore.p12
redis.ssl.keystore.password=$KEYSTORE_PASSWORD
redis.ssl.truststore.path=classpath:ssl/client-truststore.p12
redis.ssl.truststore.password=$KEYSTORE_PASSWORD

# No Redis password needed for certificate auth
redis.password=
EOF

echo "7️⃣  Creating comparison files..."
cd ..
mkdir -p src/main/resources/ssl-shared
cp ssl-certs-shared/shared/client-keystore.p12 src/main/resources/ssl-shared/
cp ssl-certs-shared/shared/client-truststore.p12 src/main/resources/ssl-shared/

echo ""
echo "🎉 SHARED certificate setup completed!"
echo ""
echo "⚠️  WARNING SUMMARY:"
echo "   - Both Redis server and Java client use the SAME certificate"
echo "   - This reduces security isolation"
echo "   - NOT recommended for production environments"
echo "   - Use this only for testing/educational purposes"
echo ""
echo "📋 Files created:"
echo "   - Shared certificate: ssl-certs-shared/shared/shared-cert.pem"
echo "   - Server keystore: ssl-certs-shared/shared/server-keystore.p12"
echo "   - Client keystore: ssl-certs-shared/shared/client-keystore.p12"
echo "   - Redis config: ssl-certs-shared/redis-ssl-shared.conf"
echo ""
echo "🔍 Certificate Analysis:"
echo "   - Extended Key Usage: serverAuth, clientAuth (BOTH)"
echo "   - Subject: $SHARED_SUBJECT"
echo "   - Same private key used by both server and client"
echo ""
echo "🚀 To test:"
echo "   1. redis-server ssl-certs-shared/redis-ssl-shared.conf"
echo "   2. Use application-shared-ssl.properties"
echo "   3. Compare security implications with separate certificates"
echo ""
echo "✅ RECOMMENDED: Use the original separate certificate setup instead!"
