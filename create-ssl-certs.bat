@echo off
REM SSL Certificate Creation Script for Redis 2-Way SSL (Windows Version)
REM This script creates all necessary certificates and keystores

echo 🔐 Creating SSL certificates for Redis 2-Way SSL authentication...

REM Configuration
set CA_SUBJECT="/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT Department/CN=Redis-CA"
set SERVER_SUBJECT="/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT Department/CN=redis-server"
set CLIENT_SUBJECT="/C=US/ST=CA/L=San Francisco/O=MyOrg/OU=IT Department/CN=redis-client"
set KEYSTORE_PASSWORD=changeit
set CERT_DAYS=365

REM Create directory structure
echo 📁 Creating directory structure...
mkdir ssl-certs\ca 2>nul
mkdir ssl-certs\server 2>nul
mkdir ssl-certs\client 2>nul
cd ssl-certs

echo 1️⃣  Creating Certificate Authority (CA)...
REM Generate CA private key
openssl genrsa -out ca/ca-key.pem 4096

REM Generate CA certificate (self-signed)
openssl req -new -x509 -days %CERT_DAYS% -key ca/ca-key.pem -sha256 -out ca/ca-cert.pem -subj %CA_SUBJECT%

echo 2️⃣  Creating Server Certificate (for Redis)...
REM Generate server private key
openssl genrsa -out server/server-key.pem 4096

REM Generate server certificate signing request (CSR)
openssl req -subj %SERVER_SUBJECT% -sha256 -new -key server/server-key.pem -out server/server.csr

REM Create extensions file for server certificate
echo authorityKeyIdentifier=keyid,issuer > server/server-extensions.conf
echo basicConstraints=CA:FALSE >> server/server-extensions.conf
echo keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment >> server/server-extensions.conf
echo subjectAltName = @alt_names >> server/server-extensions.conf
echo. >> server/server-extensions.conf
echo [alt_names] >> server/server-extensions.conf
echo DNS.1 = redis-server >> server/server-extensions.conf
echo DNS.2 = localhost >> server/server-extensions.conf
echo DNS.3 = redis.local >> server/server-extensions.conf
echo IP.1 = 127.0.0.1 >> server/server-extensions.conf
echo IP.2 = ::1 >> server/server-extensions.conf

REM Sign server certificate with CA
openssl x509 -req -in server/server.csr -CA ca/ca-cert.pem -CAkey ca/ca-key.pem -CAcreateserial -out server/server-cert.pem -days %CERT_DAYS% -extensions v3_req -extfile server/server-extensions.conf

echo 3️⃣  Creating Client Certificate (for Java Application)...
REM Generate client private key
openssl genrsa -out client/client-key.pem 4096

REM Generate client certificate signing request (CSR)
openssl req -subj %CLIENT_SUBJECT% -sha256 -new -key client/client-key.pem -out client/client.csr

REM Create extensions file for client certificate
echo authorityKeyIdentifier=keyid,issuer > client/client-extensions.conf
echo basicConstraints=CA:FALSE >> client/client-extensions.conf
echo keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment >> client/client-extensions.conf
echo extendedKeyUsage = clientAuth >> client/client-extensions.conf

REM Sign client certificate with CA
openssl x509 -req -in client/client.csr -CA ca/ca-cert.pem -CAkey ca/ca-key.pem -CAcreateserial -out client/client-cert.pem -days %CERT_DAYS% -extensions v3_req -extfile client/client-extensions.conf

echo 4️⃣  Creating Keystores and Truststores...

REM Create Client Keystore (PKCS12)
echo    📦 Creating client keystore...
openssl pkcs12 -export -in client/client-cert.pem -inkey client/client-key.pem -out client/client-keystore.p12 -name "redis-client" -password pass:%KEYSTORE_PASSWORD%

REM Create Client Truststore (PKCS12)
echo    📦 Creating client truststore...
keytool -import -file ca/ca-cert.pem -alias ca-cert -keystore client/client-truststore.p12 -storetype PKCS12 -storepass %KEYSTORE_PASSWORD% -noprompt

REM Optionally import server certificate into client truststore for verification
keytool -import -file server/server-cert.pem -alias server-cert -keystore client/client-truststore.p12 -storetype PKCS12 -storepass %KEYSTORE_PASSWORD% -noprompt

REM Create Server Keystore (for Redis)
echo    📦 Creating server keystore...
openssl pkcs12 -export -in server/server-cert.pem -inkey server/server-key.pem -out server/server-keystore.p12 -name "redis-server" -password pass:%KEYSTORE_PASSWORD%

REM Create Server Truststore (for Redis)
echo    📦 Creating server truststore...
keytool -import -file ca/ca-cert.pem -alias ca-cert -keystore server/server-truststore.p12 -storetype PKCS12 -storepass %KEYSTORE_PASSWORD% -noprompt

echo 5️⃣  Verifying certificates...
REM Verify certificates
echo    ✅ Verifying client certificate...
openssl verify -CAfile ca/ca-cert.pem client/client-cert.pem

echo    ✅ Verifying server certificate...
openssl verify -CAfile ca/ca-cert.pem server/server-cert.pem

echo 6️⃣  Creating Redis configuration...
echo # Redis SSL Configuration for 2-Way SSL > redis-ssl.conf
echo. >> redis-ssl.conf
echo # Disable non-SSL port and enable SSL port >> redis-ssl.conf
echo port 0 >> redis-ssl.conf
echo tls-port 6380 >> redis-ssl.conf
echo bind 127.0.0.1 >> redis-ssl.conf
echo. >> redis-ssl.conf
echo # Server Certificate Configuration >> redis-ssl.conf
for /f %%i in ('cd') do set CURRENT_DIR=%%i
echo tls-cert-file %CURRENT_DIR%/server/server-cert.pem >> redis-ssl.conf
echo tls-key-file %CURRENT_DIR%/server/server-key.pem >> redis-ssl.conf
echo tls-ca-cert-file %CURRENT_DIR%/ca/ca-cert.pem >> redis-ssl.conf
echo. >> redis-ssl.conf
echo # Enable client certificate verification (2-way SSL) >> redis-ssl.conf
echo tls-auth-clients yes >> redis-ssl.conf
echo. >> redis-ssl.conf
echo # Protocol and cipher configuration >> redis-ssl.conf
echo tls-protocols "TLSv1.2 TLSv1.3" >> redis-ssl.conf
echo tls-ciphers "ECDHE-RSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-RSA-AES256-SHA384" >> redis-ssl.conf
echo. >> redis-ssl.conf
echo # Logging >> redis-ssl.conf
echo loglevel notice >> redis-ssl.conf

echo 7️⃣  Creating Spring Boot SSL directory...
cd ..
mkdir src\main\resources\ssl 2>nul
copy ssl-certs\client\client-keystore.p12 src\main\resources\ssl\ >nul
copy ssl-certs\client\client-truststore.p12 src\main\resources\ssl\ >nul

echo.
echo 🎉 SSL Certificate setup completed successfully!
echo.
echo 📋 Summary of created files:
echo    CA Certificate: ssl-certs/ca/ca-cert.pem
echo    Server Certificate: ssl-certs/server/server-cert.pem
echo    Client Certificate: ssl-certs/client/client-cert.pem
echo    Client Keystore: ssl-certs/client/client-keystore.p12
echo    Client Truststore: ssl-certs/client/client-truststore.p12
echo    Redis Config: ssl-certs/redis-ssl.conf
echo.
echo 🚀 Next steps:
echo    1. Start Redis with SSL:
echo       redis-server ssl-certs/redis-ssl.conf
echo.
echo    2. Update your application.properties:
echo       redis.ssl.enabled=true
echo       redis.port=6380
echo       redis.ssl.keystore.password=%KEYSTORE_PASSWORD%
echo       redis.ssl.truststore.password=%KEYSTORE_PASSWORD%
echo.
echo    3. Test the connection:
echo       redis-cli --tls --cert ssl-certs/client/client-cert.pem --key ssl-certs/client/client-key.pem --cacert ssl-certs/ca/ca-cert.pem -p 6380 ping
echo.
echo 🔐 Passwords used:
echo    Keystore/Truststore password: %KEYSTORE_PASSWORD%
echo    (Change these in production!)

pause
