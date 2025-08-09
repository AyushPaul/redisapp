#!/bin/bash

# SSL Setup Verification Script
# This script verifies that all SSL components are correctly configured

echo "🔍 Verifying SSL Setup for Redis 2-Way Authentication..."

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Function to print status
print_status() {
    if [ $1 -eq 0 ]; then
        echo -e "${GREEN}✅ $2${NC}"
    else
        echo -e "${RED}❌ $2${NC}"
    fi
}

print_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

# Check if SSL certificates directory exists
echo "1️⃣  Checking certificate files..."

if [ -d "ssl-certs" ]; then
    print_status 0 "SSL certificates directory exists"
    
    # Check individual certificate files
    files=(
        "ssl-certs/ca/ca-cert.pem"
        "ssl-certs/server/server-cert.pem" 
        "ssl-certs/client/client-cert.pem"
        "ssl-certs/client/client-keystore.p12"
        "ssl-certs/client/client-truststore.p12"
    )
    
    for file in "${files[@]}"; do
        if [ -f "$file" ]; then
            print_status 0 "Found $file"
        else
            print_status 1 "Missing $file"
        fi
    done
else
    print_status 1 "SSL certificates directory not found"
    echo "Run './create-ssl-certs.sh' to create certificates"
    exit 1
fi

echo ""
echo "2️⃣  Checking Spring Boot SSL resources..."

# Check if SSL files exist in Spring Boot resources
if [ -d "src/main/resources/ssl" ]; then
    print_status 0 "Spring Boot SSL directory exists"
    
    if [ -f "src/main/resources/ssl/client-keystore.p12" ]; then
        print_status 0 "Client keystore found in resources"
    else
        print_status 1 "Client keystore missing in resources"
    fi
    
    if [ -f "src/main/resources/ssl/client-truststore.p12" ]; then
        print_status 0 "Client truststore found in resources"
    else
        print_status 1 "Client truststore missing in resources"
    fi
else
    print_status 1 "Spring Boot SSL directory not found"
fi

echo ""
echo "3️⃣  Verifying certificate validity..."

# Check certificate expiry
if [ -f "ssl-certs/client/client-cert.pem" ]; then
    expiry=$(openssl x509 -in ssl-certs/client/client-cert.pem -noout -enddate | cut -d= -f2)
    echo "Client certificate expires: $expiry"
    
    # Check if certificate is still valid
    if openssl x509 -in ssl-certs/client/client-cert.pem -noout -checkend 86400 > /dev/null 2>&1; then
        print_status 0 "Client certificate is valid"
    else
        print_status 1 "Client certificate is expired or expiring within 24 hours"
    fi
fi

# Verify certificate chain
if [ -f "ssl-certs/ca/ca-cert.pem" ] && [ -f "ssl-certs/client/client-cert.pem" ]; then
    if openssl verify -CAfile ssl-certs/ca/ca-cert.pem ssl-certs/client/client-cert.pem > /dev/null 2>&1; then
        print_status 0 "Certificate chain is valid"
    else
        print_status 1 "Certificate chain verification failed"
    fi
fi

echo ""
echo "4️⃣  Checking keystore integrity..."

# Check keystore passwords and contents
if [ -f "ssl-certs/client/client-keystore.p12" ]; then
    if keytool -list -keystore ssl-certs/client/client-keystore.p12 -storetype PKCS12 -storepass changeit > /dev/null 2>&1; then
        print_status 0 "Client keystore is accessible with default password"
    else
        print_status 1 "Cannot access client keystore (wrong password or corrupted)"
    fi
fi

if [ -f "ssl-certs/client/client-truststore.p12" ]; then
    if keytool -list -keystore ssl-certs/client/client-truststore.p12 -storetype PKCS12 -storepass changeit > /dev/null 2>&1; then
        print_status 0 "Client truststore is accessible with default password"
    else
        print_status 1 "Cannot access client truststore (wrong password or corrupted)"
    fi
fi

echo ""
echo "5️⃣  Checking application configuration..."

# Check if application properties are configured for SSL
if [ -f "src/main/resources/application.properties" ]; then
    if grep -q "redis.ssl.enabled=true" src/main/resources/application.properties; then
        print_status 0 "SSL is enabled in application.properties"
    else
        print_warning "SSL is not enabled in application.properties"
        echo "   Set 'redis.ssl.enabled=true' to enable SSL"
    fi
    
    if grep -q "redis.port=6380" src/main/resources/application.properties; then
        print_status 0 "Redis SSL port (6380) is configured"
    else
        print_warning "Redis SSL port not configured"
        echo "   Set 'redis.port=6380' for SSL connection"
    fi
else
    print_status 1 "Application properties file not found"
fi

echo ""
echo "6️⃣  Checking Redis SSL configuration..."

if [ -f "ssl-certs/redis-ssl.conf" ]; then
    print_status 0 "Redis SSL configuration file exists"
    
    if grep -q "tls-auth-clients yes" ssl-certs/redis-ssl.conf; then
        print_status 0 "2-Way SSL (client authentication) is enabled"
    else
        print_status 1 "2-Way SSL is not configured in Redis"
    fi
else
    print_status 1 "Redis SSL configuration file not found"
fi

echo ""
echo "7️⃣  Testing certificate tools availability..."

# Check if required tools are available
tools=("openssl" "keytool" "redis-server" "redis-cli")

for tool in "${tools[@]}"; do
    if command -v $tool > /dev/null 2>&1; then
        print_status 0 "$tool is available"
    else
        print_status 1 "$tool is not installed"
    fi
done

echo ""
echo "📋 Summary and Next Steps:"
echo ""

if [ -f "ssl-certs/redis-ssl.conf" ] && [ -f "src/main/resources/ssl/client-keystore.p12" ]; then
    echo "✅ SSL setup appears to be complete!"
    echo ""
    echo "🚀 To test the setup:"
    echo "   1. Start Redis with SSL:"
    echo "      redis-server ssl-certs/redis-ssl.conf"
    echo ""
    echo "   2. Update application.properties:"
    echo "      redis.ssl.enabled=true"
    echo "      redis.port=6380"
    echo ""
    echo "   3. Start your Spring Boot application:"
    echo "      ./gradlew bootRun"
    echo ""
    echo "   4. Test the connection:"
    echo "      curl -X POST http://localhost:8080/api/redis/set \\"
    echo "        -H 'Content-Type: application/json' \\"
    echo "        -d '{\"key\":\"test\",\"value\":\"ssl-test\"}'"
else
    echo "❌ SSL setup is incomplete!"
    echo ""
    echo "🔧 Required actions:"
    echo "   1. Run './create-ssl-certs.sh' to create certificates"
    echo "   2. Update application.properties for SSL"
    echo "   3. Configure Redis for SSL"
fi

echo ""
echo "📚 For detailed setup instructions, see:"
echo "   - ssl-setup-guide.md"
echo "   - SSL-FAQ.md"
echo "   - application-ssl.properties (example configuration)"
