#!/bin/bash

# SSL Certificate Creation Script for Redis 2-Way SSL
# This script creates all necessary certificates and keystores

set -e  # Exit on any error

echo "🔐 Creating SSL certificates for Redis 2-Way SSL authentication..."

# Configuration
CA_SUBJECT="/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT Department/CN=Redis-CA"
SERVER_SUBJECT="/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT Department/CN=redis-server"
CLIENT_SUBJECT="/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT Department/CN=redis-client"
KEYSTORE_PASSWORD="changeit"
CERT_DAYS=365

# Create directory structure
echo "📁 Creating directory structure..."
mkdir -p ssl-certs/{ca,server,client}
cd ssl-certs

echo "1️⃣  Creating Certificate Authority (CA)..."
# Generate CA private key
openssl genrsa -out ca/ca-key.pem 4096

# Generate CA certificate (self-signed)
openssl req -new -x509 -days $CERT_DAYS -key ca/ca-key.pem -sha256 -out ca/ca-cert.pem -subj "$CA_SUBJECT"

echo "2️⃣  Creating Server Certificate (for Redis)..."
# Generate server private key
openssl genrsa -out server/server-key.pem 4096

# Generate server certificate signing request (CSR)
openssl req -subj "$SERVER_SUBJECT" -sha256 -new -key server/server-key.pem -out server/server.csr

# Create extensions file for server certificate
cat > server/server-extensions.conf << EOF
authorityKeyIdentifier=keyid,issuer
basicConstraints=CA:FALSE
keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment
subjectAltName = @alt_names

[alt_names]
DNS.1 = redis-server
DNS.2 = localhost
DNS.3 = redis.local
IP.1 = 127.0.0.1
IP.2 = ::1
EOF

# Sign server certificate with CA
openssl x509 -req -in server/server.csr -CA ca/ca-cert.pem -CAkey ca/ca-key.pem -CAcreateserial -out server/server-cert.pem -days $CERT_DAYS -extensions v3_req -extfile server/server-extensions.conf

echo "3️⃣  Creating Client Certificate (for Java Application)..."
# Generate client private key
openssl genrsa -out client/client-key.pem 4096

# Generate client certificate signing request (CSR)
openssl req -subj "$CLIENT_SUBJECT" -sha256 -new -key client/client-key.pem -out client/client.csr

# Create extensions file for client certificate
cat > client/client-extensions.conf << EOF
authorityKeyIdentifier=keyid,issuer
basicConstraints=CA:FALSE
keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment
extendedKeyUsage = clientAuth
EOF

# Sign client certificate with CA
openssl x509 -req -in client/client.csr -CA ca/ca-cert.pem -CAkey ca/ca-key.pem -CAcreateserial -out client/client-cert.pem -days $CERT_DAYS -extensions v3_req -extfile client/client-extensions.conf

echo "4️⃣  Creating Keystores and Truststores..."

# Create Client Keystore (PKCS12)
echo "   📦 Creating client keystore..."
openssl pkcs12 -export -in client/client-cert.pem -inkey client/client-key.pem -out client/client-keystore.p12 -name "redis-client" -password pass:$KEYSTORE_PASSWORD

# Create Client Truststore (PKCS12)
echo "   📦 Creating client truststore..."
keytool -import -file ca/ca-cert.pem -alias ca-cert -keystore client/client-truststore.p12 -storetype PKCS12 -storepass $KEYSTORE_PASSWORD -noprompt

# Optionally import server certificate into client truststore for verification
keytool -import -file server/server-cert.pem -alias server-cert -keystore client/client-truststore.p12 -storetype PKCS12 -storepass $KEYSTORE_PASSWORD -noprompt

# Create Server Keystore (for Redis)
echo "   📦 Creating server keystore..."
openssl pkcs12 -export -in server/server-cert.pem -inkey server/server-key.pem -out server/server-keystore.p12 -name "redis-server" -password pass:$KEYSTORE_PASSWORD

# Create Server Truststore (for Redis)
echo "   📦 Creating server truststore..."
keytool -import -file ca/ca-cert.pem -alias ca-cert -keystore server/server-truststore.p12 -storetype PKCS12 -storepass $KEYSTORE_PASSWORD -noprompt

echo "5️⃣  Setting file permissions..."
# Set secure permissions
chmod 600 ca/ca-key.pem server/server-key.pem client/client-key.pem
chmod 644 ca/ca-cert.pem server/server-cert.pem client/client-cert.pem
chmod 600 client/client-keystore.p12 client/client-truststore.p12
chmod 600 server/server-keystore.p12 server/server-truststore.p12

echo "6️⃣  Verifying certificates..."
# Verify certificates
echo "   ✅ Verifying client certificate..."
openssl verify -CAfile ca/ca-cert.pem client/client-cert.pem

echo "   ✅ Verifying server certificate..."
openssl verify -CAfile ca/ca-cert.pem server/server-cert.pem

echo "7️⃣  Creating Redis configuration..."
cat > redis-ssl.conf << EOF
# Redis SSL Configuration for 2-Way SSL

# Disable non-SSL port and enable SSL port
port 0
tls-port 6380
bind 127.0.0.1

# Server Certificate Configuration
tls-cert-file $(pwd)/server/server-cert.pem
tls-key-file $(pwd)/server/server-key.pem
tls-ca-cert-file $(pwd)/ca/ca-cert.pem

# Enable client certificate verification (2-way SSL)
tls-auth-clients yes

# Protocol and cipher configuration
tls-protocols "TLSv1.2 TLSv1.3"
tls-ciphers "ECDHE-RSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-RSA-AES256-SHA384"

# Logging
loglevel notice
EOF

echo "8️⃣  Creating Spring Boot SSL directory..."
cd ..
mkdir -p src/main/resources/ssl
cp ssl-certs/client/client-keystore.p12 src/main/resources/ssl/
cp ssl-certs/client/client-truststore.p12 src/main/resources/ssl/

echo ""
echo "🎉 SSL Certificate setup completed successfully!"
echo ""
echo "📋 Summary of created files:"
echo "   CA Certificate: ssl-certs/ca/ca-cert.pem"
echo "   Server Certificate: ssl-certs/server/server-cert.pem"
echo "   Client Certificate: ssl-certs/client/client-cert.pem"
echo "   Client Keystore: ssl-certs/client/client-keystore.p12"
echo "   Client Truststore: ssl-certs/client/client-truststore.p12"
echo "   Redis Config: ssl-certs/redis-ssl.conf"
echo ""
echo "🚀 Next steps:"
echo "   1. Start Redis with SSL:"
echo "      redis-server ssl-certs/redis-ssl.conf"
echo ""
echo "   2. Update your application.properties:"
echo "      redis.ssl.enabled=true"
echo "      redis.port=6380"
echo "      redis.ssl.keystore.password=$KEYSTORE_PASSWORD"
echo "      redis.ssl.truststore.password=$KEYSTORE_PASSWORD"
echo ""
echo "   3. Test the connection:"
echo "      redis-cli --tls --cert ssl-certs/client/client-cert.pem --key ssl-certs/client/client-key.pem --cacert ssl-certs/ca/ca-cert.pem -p 6380 ping"
echo ""
echo "🔐 Passwords used:"
echo "   Keystore/Truststore password: $KEYSTORE_PASSWORD"
echo "   (Change these in production!)"
