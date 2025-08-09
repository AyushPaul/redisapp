@echo off
REM Venafi JKS Certificate Conversion Script (Windows Version)
REM Converts Venafi JKS certificate for use with Redis 2-Way SSL

echo 🔐 Converting Venafi JKS Certificate for Redis 2-Way SSL...

REM Get required information from user
echo 📋 Please provide the following information:
echo.

set /p JKS_FILE="Path to your Venafi JKS file: "
set /p KEYSTORE_PASSWORD="JKS keystore password: "
set /p TRUSTSTORE_PASSWORD="JKS truststore password (press Enter if same as keystore): "

REM Use keystore password for truststore if not specified
if "%TRUSTSTORE_PASSWORD%"=="" set TRUSTSTORE_PASSWORD=%KEYSTORE_PASSWORD%

REM Validate JKS file exists
if not exist "%JKS_FILE%" (
    echo ❌ Error: JKS file '%JKS_FILE%' not found!
    pause
    exit /b 1
)

echo.
echo 🔍 Analyzing JKS certificate...

REM List certificate aliases
echo Certificates found in JKS:
keytool -list -keystore "%JKS_FILE%" -storepass "%KEYSTORE_PASSWORD%" 2>nul | findstr "Alias name:"

echo.
set /p CERT_ALIAS="Certificate alias name (from above list): "

REM Verify the alias exists
keytool -list -keystore "%JKS_FILE%" -storepass "%KEYSTORE_PASSWORD%" -alias "%CERT_ALIAS%" >nul 2>&1
if errorlevel 1 (
    echo ❌ Error: Certificate alias '%CERT_ALIAS%' not found in JKS file!
    pause
    exit /b 1
)

echo.
echo ✅ Certificate alias '%CERT_ALIAS%' found!

REM Create directory structure
echo 📁 Creating directory structure...
mkdir ssl-venafi\client 2>nul
mkdir ssl-venafi\server 2>nul
mkdir ssl-venafi\ca 2>nul
mkdir ssl-venafi\temp 2>nul

echo 1️⃣  Converting JKS to PKCS12 for Spring Boot...

REM Convert JKS to PKCS12 for client keystore
keytool -importkeystore -srckeystore "%JKS_FILE%" -srcstoretype JKS -srcstorepass "%KEYSTORE_PASSWORD%" -srcalias "%CERT_ALIAS%" -destkeystore ssl-venafi\client\venafi-client-keystore.p12 -deststoretype PKCS12 -deststorepass "%KEYSTORE_PASSWORD%" -destalias venafi-client

echo 2️⃣  Extracting certificate for Redis server...

REM Export certificate to PEM format
keytool -exportcert -keystore "%JKS_FILE%" -storepass "%KEYSTORE_PASSWORD%" -alias "%CERT_ALIAS%" -rfc -file ssl-venafi\server\venafi-server-cert.pem

echo 3️⃣  Extracting private key for Redis server...

REM Create temporary PKCS12 for key extraction
keytool -importkeystore -srckeystore "%JKS_FILE%" -srcstoretype JKS -srcstorepass "%KEYSTORE_PASSWORD%" -srcalias "%CERT_ALIAS%" -destkeystore ssl-venafi\temp\temp-venafi.p12 -deststoretype PKCS12 -deststorepass "%KEYSTORE_PASSWORD%"

REM Extract private key from PKCS12 to PEM
openssl pkcs12 -in ssl-venafi\temp\temp-venafi.p12 -nocerts -nodes -passin pass:"%KEYSTORE_PASSWORD%" -out ssl-venafi\server\venafi-server-key.pem

echo 4️⃣  Extracting CA certificates...

REM Extract CA certificates (certificate chain)
openssl pkcs12 -in ssl-venafi\temp\temp-venafi.p12 -cacerts -nokeys -passin pass:"%KEYSTORE_PASSWORD%" -out ssl-venafi\ca\venafi-ca-chain.pem 2>nul
if errorlevel 1 (
    echo    ⚠️  No CA certificates found in chain, using self-signed approach...
    copy ssl-venafi\server\venafi-server-cert.pem ssl-venafi\ca\venafi-ca-chain.pem >nul
)

REM Clean up temp files
del ssl-venafi\temp\temp-venafi.p12 2>nul

echo 5️⃣  Creating truststore for Spring Boot...

REM Create truststore with CA certificates
keytool -import -file ssl-venafi\ca\venafi-ca-chain.pem -alias venafi-ca -keystore ssl-venafi\client\venafi-truststore.p12 -storetype PKCS12 -storepass "%TRUSTSTORE_PASSWORD%" -noprompt

echo 6️⃣  Creating Redis SSL configuration...

REM Create Redis configuration file
for /f %%i in ('cd') do set CURRENT_DIR=%%i
echo # Redis SSL Configuration with Venafi certificate > ssl-venafi\redis-venafi-ssl.conf
echo. >> ssl-venafi\redis-venafi-ssl.conf
echo # Disable non-SSL port, enable SSL port >> ssl-venafi\redis-venafi-ssl.conf
echo port 0 >> ssl-venafi\redis-venafi-ssl.conf
echo tls-port 6380 >> ssl-venafi\redis-venafi-ssl.conf
echo bind 127.0.0.1 >> ssl-venafi\redis-venafi-ssl.conf
echo. >> ssl-venafi\redis-venafi-ssl.conf
echo # Venafi Server Certificate Configuration >> ssl-venafi\redis-venafi-ssl.conf
echo tls-cert-file %CURRENT_DIR%\ssl-venafi\server\venafi-server-cert.pem >> ssl-venafi\redis-venafi-ssl.conf
echo tls-key-file %CURRENT_DIR%\ssl-venafi\server\venafi-server-key.pem >> ssl-venafi\redis-venafi-ssl.conf
echo tls-ca-cert-file %CURRENT_DIR%\ssl-venafi\ca\venafi-ca-chain.pem >> ssl-venafi\redis-venafi-ssl.conf
echo. >> ssl-venafi\redis-venafi-ssl.conf
echo # Enable client certificate verification (2-way SSL) >> ssl-venafi\redis-venafi-ssl.conf
echo tls-auth-clients yes >> ssl-venafi\redis-venafi-ssl.conf
echo. >> ssl-venafi\redis-venafi-ssl.conf
echo # Protocol configuration >> ssl-venafi\redis-venafi-ssl.conf
echo tls-protocols "TLSv1.2 TLSv1.3" >> ssl-venafi\redis-venafi-ssl.conf
echo tls-ciphers "ECDHE-RSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256" >> ssl-venafi\redis-venafi-ssl.conf
echo. >> ssl-venafi\redis-venafi-ssl.conf
echo # Logging >> ssl-venafi\redis-venafi-ssl.conf
echo loglevel notice >> ssl-venafi\redis-venafi-ssl.conf

echo 7️⃣  Creating Spring Boot SSL directory...

REM Create SSL directory in Spring Boot project
mkdir src\main\resources\ssl 2>nul

REM Copy keystores to Spring Boot resources
copy ssl-venafi\client\venafi-client-keystore.p12 src\main\resources\ssl\ >nul
copy ssl-venafi\client\venafi-truststore.p12 src\main\resources\ssl\ >nul

echo 8️⃣  Creating application properties template...

REM Create application properties template
echo # Spring Boot Redis Application - Venafi SSL Configuration > application-venafi-ssl.properties
echo. >> application-venafi-ssl.properties
echo spring.application.name=redisapp >> application-venafi-ssl.properties
echo. >> application-venafi-ssl.properties
echo # Server Configuration >> application-venafi-ssl.properties
echo server.port=8080 >> application-venafi-ssl.properties
echo. >> application-venafi-ssl.properties
echo # Redis SSL Configuration using Venafi certificate >> application-venafi-ssl.properties
echo redis.host=localhost >> application-venafi-ssl.properties
echo redis.port=6380 >> application-venafi-ssl.properties
echo redis.database=0 >> application-venafi-ssl.properties
echo redis.ssl.enabled=true >> application-venafi-ssl.properties
echo. >> application-venafi-ssl.properties
echo # Venafi Certificate Configuration >> application-venafi-ssl.properties
echo redis.ssl.keystore.path=classpath:ssl/venafi-client-keystore.p12 >> application-venafi-ssl.properties
echo redis.ssl.keystore.password=%KEYSTORE_PASSWORD% >> application-venafi-ssl.properties
echo redis.ssl.truststore.path=classpath:ssl/venafi-truststore.p12 >> application-venafi-ssl.properties
echo redis.ssl.truststore.password=%TRUSTSTORE_PASSWORD% >> application-venafi-ssl.properties
echo. >> application-venafi-ssl.properties
echo # No Redis password needed for certificate-based auth >> application-venafi-ssl.properties
echo redis.password= >> application-venafi-ssl.properties
echo. >> application-venafi-ssl.properties
echo # Connection timeout >> application-venafi-ssl.properties
echo redis.timeout=5000 >> application-venafi-ssl.properties
echo. >> application-venafi-ssl.properties
echo # Redis Retry Configuration >> application-venafi-ssl.properties
echo redis.retry.max-attempts=3 >> application-venafi-ssl.properties
echo redis.retry.initial-delay=100 >> application-venafi-ssl.properties
echo redis.retry.max-delay=2000 >> application-venafi-ssl.properties
echo redis.operation.timeout=5000 >> application-venafi-ssl.properties

echo 9️⃣  Verifying certificate conversion...

echo    ✅ Checking client keystore...
keytool -list -keystore ssl-venafi\client\venafi-client-keystore.p12 -storetype PKCS12 -storepass "%KEYSTORE_PASSWORD%" | more

echo    ✅ Checking truststore...
keytool -list -keystore ssl-venafi\client\venafi-truststore.p12 -storetype PKCS12 -storepass "%TRUSTSTORE_PASSWORD%" | more

echo    ✅ Checking certificate details...
openssl x509 -in ssl-venafi\server\venafi-server-cert.pem -noout -subject -issuer -dates

REM Clean up temp directory
rmdir ssl-venafi\temp 2>nul

echo.
echo 🎉 Venafi JKS certificate conversion completed successfully!
echo.
echo 📋 Created files:
echo    Client Keystore: ssl-venafi\client\venafi-client-keystore.p12
echo    Client Truststore: ssl-venafi\client\venafi-truststore.p12
echo    Server Certificate: ssl-venafi\server\venafi-server-cert.pem
echo    Server Private Key: ssl-venafi\server\venafi-server-key.pem
echo    CA Chain: ssl-venafi\ca\venafi-ca-chain.pem
echo    Redis Config: ssl-venafi\redis-venafi-ssl.conf
echo    Spring Boot Config: application-venafi-ssl.properties
echo.
echo 📁 Spring Boot files copied to:
echo    src\main\resources\ssl\venafi-client-keystore.p12
echo    src\main\resources\ssl\venafi-truststore.p12
echo.
echo 🚀 Next steps:
echo    1. Start Redis with SSL:
echo       redis-server ssl-venafi\redis-venafi-ssl.conf
echo.
echo    2. Update your application.properties with Venafi settings:
echo       copy application-venafi-ssl.properties src\main\resources\application.properties
echo.
echo    3. Test the setup:
echo       gradlew bootRun
echo.
echo    4. Verify connection:
echo       curl -X POST http://localhost:8080/api/redis/set ^
echo         -H "Content-Type: application/json" ^
echo         -d "{\"key\":\"venafi-test\",\"value\":\"working\"}"
echo.
echo 📋 Certificate Information:
echo    Source: %JKS_FILE%
echo    Alias: %CERT_ALIAS%
echo    Format: Converted from JKS to PKCS12
echo.
echo ⚠️  Security Notes:
echo    - Keep your JKS file secure
echo    - Monitor certificate expiry dates
echo    - Plan for certificate renewal
echo    - Use strong passwords in production

pause
