package com.example.redisapp.util;

import java.io.*;
import java.security.*;
import java.security.cert.Certificate;
import java.security.cert.CertificateException;
import java.security.cert.X509Certificate;
import java.util.Enumeration;
import java.util.Base64;

/**
 * Utility class to convert JKS certificates to formats needed for Redis 2-Way SSL
 * 
 * This class converts a Venafi JKS certificate to:
 * - PKCS12 keystores for Spring Boot
 * - PEM files for Redis server configuration
 * - Configuration files for both Spring Boot and Redis
 * 
 * Usage:
 * 1. Update the main method with your JKS file details
 * 2. Run this class as a Java application
 * 3. Use the generated files in your Redis SSL setup
 */
public class JksConverter {
    
    /**
     * Main method to run the JKS conversion
     * Update the parameters below with your actual values
     */
    public static void main(String[] args) {
        try {
            // *** UPDATE THESE VALUES WITH YOUR ACTUAL JKS DETAILS ***
            String jksFilePath = "C:/path/to/your-venafi-cert.jks";  // Update this path
            String keystorePassword = "your_keystore_password";        // Update this password
            String certificateAlias = "your_cert_alias";              // Update this alias (or use listAliases first)
            String outputDirectory = "src/main/resources/ssl/";        // Output directory
            
            // First, list available aliases to help you find the correct one
            System.out.println("🔍 Analyzing JKS file...");
            listJksAliases(jksFilePath, keystorePassword);
            
            System.out.println("\n🔄 Converting JKS certificate...");
            convertJksToPkcs12(jksFilePath, keystorePassword, certificateAlias, outputDirectory);
            
        } catch (Exception e) {
            System.err.println("❌ Error during conversion: " + e.getMessage());
            e.printStackTrace();
        }
    }
    
    /**
     * List all aliases in the JKS file to help identify the correct certificate
     */
    public static void listJksAliases(String jksPath, String password) {
        try {
            KeyStore keyStore = KeyStore.getInstance("JKS");
            try (FileInputStream fis = new FileInputStream(jksPath)) {
                keyStore.load(fis, password.toCharArray());
            }
            
            System.out.println("📋 Available aliases in JKS file:");
            Enumeration<String> aliases = keyStore.aliases();
            while (aliases.hasMoreElements()) {
                String alias = aliases.nextElement();
                System.out.print("   - " + alias);
                
                if (keyStore.isKeyEntry(alias)) {
                    System.out.print(" (Contains private key)");
                }
                if (keyStore.isCertificateEntry(alias)) {
                    System.out.print(" (Contains certificate)");
                }
                System.out.println();
            }
        } catch (Exception e) {
            System.err.println("❌ Error listing aliases: " + e.getMessage());
        }
    }
    
    /**
     * Main conversion method that converts JKS to all required formats
     */
    public static void convertJksToPkcs12(String jksPath, String password, String alias, String outputDir) 
            throws KeyStoreException, IOException, NoSuchAlgorithmException, 
                   CertificateException, UnrecoverableKeyException {
        
        System.out.println("📁 Creating output directory: " + outputDir);
        new File(outputDir).mkdirs();
        
        // Load JKS keystore
        System.out.println("📂 Loading JKS keystore...");
        KeyStore jksKeyStore = KeyStore.getInstance("JKS");
        try (FileInputStream fis = new FileInputStream(jksPath)) {
            jksKeyStore.load(fis, password.toCharArray());
        }
        
        // Get certificate chain and private key
        System.out.println("🔑 Extracting certificate and private key...");
        Certificate[] certChain = jksKeyStore.getCertificateChain(alias);
        PrivateKey privateKey = (PrivateKey) jksKeyStore.getKey(alias, password.toCharArray());
        
        if (certChain == null) {
            throw new IllegalArgumentException("❌ Certificate chain not found for alias: " + alias);
        }
        if (privateKey == null) {
            throw new IllegalArgumentException("❌ Private key not found for alias: " + alias);
        }
        
        System.out.println("✅ Found certificate chain with " + certChain.length + " certificate(s)");
        
        // Print certificate details
        printCertificateDetails(certChain[0]);
        
        // Create PKCS12 keystore for client (Spring Boot)
        System.out.println("🔐 Creating client keystore for Spring Boot...");
        createClientKeystore(certChain, privateKey, password, outputDir);
        
        // Create truststore with CA certificates
        System.out.println("🔐 Creating truststore for Spring Boot...");
        createTruststore(certChain, password, outputDir);
        
        // Export certificates to PEM format for Redis
        System.out.println("📄 Exporting to PEM format for Redis...");
        exportToPemFormat(certChain, privateKey, outputDir);
        
        // Create configuration files
        System.out.println("⚙️ Creating configuration files...");
        createConfigurationFiles(password, outputDir);
        
        System.out.println("\n🎉 JKS conversion completed successfully!");
        System.out.println("📁 Files created in: " + new File(outputDir).getAbsolutePath());
        printNextSteps(password);
    }
    
    /**
     * Create PKCS12 keystore for Spring Boot application
     */
    private static void createClientKeystore(Certificate[] certChain, PrivateKey privateKey, 
                                           String password, String outputDir) 
            throws KeyStoreException, IOException, NoSuchAlgorithmException, CertificateException {
        
        KeyStore pkcs12KeyStore = KeyStore.getInstance("PKCS12");
        pkcs12KeyStore.load(null, null);
        
        // Add private key and certificate chain
        pkcs12KeyStore.setKeyEntry("venafi-client", privateKey, password.toCharArray(), certChain);
        
        // Save to file
        String keystorePath = outputDir + "venafi-client-keystore.p12";
        try (FileOutputStream fos = new FileOutputStream(keystorePath)) {
            pkcs12KeyStore.store(fos, password.toCharArray());
        }
        
        System.out.println("   ✅ Created: venafi-client-keystore.p12");
    }
    
    /**
     * Create truststore with CA certificates for Spring Boot application
     */
    private static void createTruststore(Certificate[] certChain, String password, String outputDir) 
            throws KeyStoreException, IOException, NoSuchAlgorithmException, CertificateException {
        
        KeyStore trustStore = KeyStore.getInstance("PKCS12");
        trustStore.load(null, null);
        
        // Add all certificates in chain to truststore
        for (int i = 0; i < certChain.length; i++) {
            String aliasName;
            if (i == 0) {
                aliasName = "venafi-server-cert"; // First cert is the server certificate
            } else {
                aliasName = "ca-cert-" + i; // Subsequent certs are CA certificates
            }
            trustStore.setCertificateEntry(aliasName, certChain[i]);
        }
        
        // Save truststore
        String truststorePath = outputDir + "venafi-truststore.p12";
        try (FileOutputStream fos = new FileOutputStream(truststorePath)) {
            trustStore.store(fos, password.toCharArray());
        }
        
        System.out.println("   ✅ Created: venafi-truststore.p12");
    }
    
    /**
     * Export certificates and private key to PEM format for Redis
     */
    private static void exportToPemFormat(Certificate[] certChain, PrivateKey privateKey, String outputDir) 
            throws IOException, CertificateException {
        
        // Export server certificate to PEM
        String serverCertPath = outputDir + "venafi-server-cert.pem";
        try (FileWriter writer = new FileWriter(serverCertPath)) {
            writer.write("-----BEGIN CERTIFICATE-----\n");
            writer.write(Base64.getMimeEncoder(64, "\n".getBytes()).encodeToString(certChain[0].getEncoded()));
            writer.write("\n-----END CERTIFICATE-----\n");
        }
        System.out.println("   ✅ Created: venafi-server-cert.pem");
        
        // Export private key to PEM
        String serverKeyPath = outputDir + "venafi-server-key.pem";
        try (FileWriter writer = new FileWriter(serverKeyPath)) {
            writer.write("-----BEGIN PRIVATE KEY-----\n");
            writer.write(Base64.getMimeEncoder(64, "\n".getBytes()).encodeToString(privateKey.getEncoded()));
            writer.write("\n-----END PRIVATE KEY-----\n");
        }
        System.out.println("   ✅ Created: venafi-server-key.pem");
        
        // Export CA chain to PEM
        String caChainPath = outputDir + "venafi-ca-chain.pem";
        try (FileWriter writer = new FileWriter(caChainPath)) {
            if (certChain.length > 1) {
                // Write CA certificates (skip first which is server cert)
                for (int i = 1; i < certChain.length; i++) {
                    writer.write("-----BEGIN CERTIFICATE-----\n");
                    writer.write(Base64.getMimeEncoder(64, "\n".getBytes()).encodeToString(certChain[i].getEncoded()));
                    writer.write("\n-----END CERTIFICATE-----\n");
                }
            } else {
                // If no CA chain, use server cert as CA (self-signed scenario)
                writer.write("-----BEGIN CERTIFICATE-----\n");
                writer.write(Base64.getMimeEncoder(64, "\n".getBytes()).encodeToString(certChain[0].getEncoded()));
                writer.write("\n-----END CERTIFICATE-----\n");
            }
        }
        System.out.println("   ✅ Created: venafi-ca-chain.pem");
    }
    
    /**
     * Create configuration files for Spring Boot and Redis
     */
    private static void createConfigurationFiles(String password, String outputDir) throws IOException {
        
        // Create application.properties for Spring Boot
        String appPropsPath = "application-venafi.properties";
        try (FileWriter writer = new FileWriter(appPropsPath)) {
            writer.write("# Spring Boot Redis Application - Venafi SSL Configuration\n");
            writer.write("spring.application.name=redisapp\n\n");
            writer.write("# Server Configuration\n");
            writer.write("server.port=8080\n\n");
            writer.write("# Redis SSL Configuration using Venafi certificate\n");
            writer.write("redis.host=localhost\n");
            writer.write("redis.port=6380\n");
            writer.write("redis.database=0\n");
            writer.write("redis.ssl.enabled=true\n\n");
            writer.write("# Venafi Certificate Configuration\n");
            writer.write("redis.ssl.keystore.path=classpath:ssl/venafi-client-keystore.p12\n");
            writer.write("redis.ssl.keystore.password=" + password + "\n");
            writer.write("redis.ssl.truststore.path=classpath:ssl/venafi-truststore.p12\n");
            writer.write("redis.ssl.truststore.password=" + password + "\n\n");
            writer.write("# No Redis password needed for certificate-based auth\n");
            writer.write("redis.password=\n\n");
            writer.write("# Connection and retry configuration\n");
            writer.write("redis.timeout=5000\n");
            writer.write("redis.retry.max-attempts=3\n");
            writer.write("redis.retry.initial-delay=100\n");
            writer.write("redis.retry.max-delay=2000\n");
            writer.write("redis.operation.timeout=5000\n\n");
            writer.write("# Logging Configuration\n");
            writer.write("logging.level.com.example.redisapp=DEBUG\n");
            writer.write("logging.level.io.lettuce=DEBUG\n\n");
            writer.write("# Actuator endpoints\n");
            writer.write("management.endpoints.web.exposure.include=health,info,metrics\n");
            writer.write("management.endpoint.health.show-details=always\n");
        }
        System.out.println("   ✅ Created: application-venafi.properties");
        
        // Create Redis configuration
        String redisConfPath = outputDir + "redis-venafi-ssl.conf";
        String currentDir = System.getProperty("user.dir").replace("\\", "/");
        try (FileWriter writer = new FileWriter(redisConfPath)) {
            writer.write("# Redis SSL Configuration with Venafi certificate\n\n");
            writer.write("# Disable non-SSL port, enable SSL port\n");
            writer.write("port 0\n");
            writer.write("tls-port 6380\n");
            writer.write("bind 127.0.0.1\n\n");
            writer.write("# Venafi Server Certificate Configuration\n");
            writer.write("tls-cert-file " + currentDir + "/" + outputDir + "venafi-server-cert.pem\n");
            writer.write("tls-key-file " + currentDir + "/" + outputDir + "venafi-server-key.pem\n");
            writer.write("tls-ca-cert-file " + currentDir + "/" + outputDir + "venafi-ca-chain.pem\n\n");
            writer.write("# Enable client certificate verification (2-way SSL)\n");
            writer.write("tls-auth-clients yes\n\n");
            writer.write("# Protocol configuration\n");
            writer.write("tls-protocols \"TLSv1.2 TLSv1.3\"\n");
            writer.write("tls-ciphers \"ECDHE-RSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256\"\n\n");
            writer.write("# Logging\n");
            writer.write("loglevel notice\n");
        }
        System.out.println("   ✅ Created: redis-venafi-ssl.conf");
    }
    
    /**
     * Print certificate details for verification
     */
    private static void printCertificateDetails(Certificate cert) {
        if (cert instanceof X509Certificate) {
            X509Certificate x509 = (X509Certificate) cert;
            System.out.println("📋 Certificate Details:");
            System.out.println("   Subject: " + x509.getSubjectDN());
            System.out.println("   Issuer: " + x509.getIssuerDN());
            System.out.println("   Valid from: " + x509.getNotBefore());
            System.out.println("   Valid until: " + x509.getNotAfter());
            System.out.println("   Serial: " + x509.getSerialNumber());
        }
    }
    
    /**
     * Print next steps for the user
     */
    private static void printNextSteps(String password) {
        System.out.println("\n🚀 Next Steps:");
        System.out.println("1. Copy generated application-venafi.properties to src/main/resources/application.properties");
        System.out.println("2. Start Redis with SSL:");
        System.out.println("   redis-server src/main/resources/ssl/redis-venafi-ssl.conf");
        System.out.println("3. Start your Spring Boot application:");
        System.out.println("   ./gradlew bootRun");
        System.out.println("4. Test the connection:");
        System.out.println("   curl -X POST http://localhost:8080/api/redis/set \\");
        System.out.println("     -H \"Content-Type: application/json\" \\");
        System.out.println("     -d '{\"key\":\"venafi-test\",\"value\":\"working\"}'");
        System.out.println("\n📋 Files created:");
        System.out.println("   - venafi-client-keystore.p12 (Spring Boot keystore)");
        System.out.println("   - venafi-truststore.p12 (Spring Boot truststore)");
        System.out.println("   - venafi-server-cert.pem (Redis server certificate)");
        System.out.println("   - venafi-server-key.pem (Redis server private key)");
        System.out.println("   - venafi-ca-chain.pem (CA certificates)");
        System.out.println("   - redis-venafi-ssl.conf (Redis configuration)");
        System.out.println("   - application-venafi.properties (Spring Boot configuration)");
        System.out.println("\n🔐 Password used: " + password);
        System.out.println("⚠️  Change passwords in production!");
    }
}
