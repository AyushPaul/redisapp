# Manual JKS Certificate Conversion (No keytool/openssl)

## 🎯 **Scenario: No Command Line Tools Available**

You have:
- ✅ JKS certificate from Venafi
- ✅ Keystore and truststore passwords
- ❌ No access to `keytool` or `openssl` commands

## 🛠️ **Solution Options**

### **Option 1: Java Code Conversion (Recommended)**

Create a Java utility class to convert your JKS certificate programmatically:

```java
package com.example.redisapp.util;

import java.io.*;
import java.security.*;
import java.security.cert.Certificate;
import java.security.cert.CertificateException;
import java.security.cert.X509Certificate;
import java.util.Enumeration;
import java.util.Base64;

public class JksConverter {
    
    public static void main(String[] args) {
        try {
            convertJksToPkcs12(
                "path/to/your-venafi-cert.jks",    // JKS file path
                "your_keystore_password",           // JKS password
                "venafi-cert-alias",                // Certificate alias
                "src/main/resources/ssl/"           // Output directory
            );
        } catch (Exception e) {
            e.printStackTrace();
        }
    }
    
    public static void convertJksToPkcs12(String jksPath, String password, 
                                         String alias, String outputDir) 
            throws KeyStoreException, IOException, NoSuchAlgorithmException, 
                   CertificateException, UnrecoverableKeyException {
        
        // Create output directory
        new File(outputDir).mkdirs();
        
        // Load JKS keystore
        KeyStore jksKeyStore = KeyStore.getInstance("JKS");
        try (FileInputStream fis = new FileInputStream(jksPath)) {
            jksKeyStore.load(fis, password.toCharArray());
        }
        
        // List all aliases (helpful for debugging)
        System.out.println("Available aliases in JKS:");
        Enumeration<String> aliases = jksKeyStore.aliases();
        while (aliases.hasMoreElements()) {
            String aliasName = aliases.nextElement();
            System.out.println("- " + aliasName);
        }
        
        // Get certificate and private key
        Certificate[] certChain = jksKeyStore.getCertificateChain(alias);
        PrivateKey privateKey = (PrivateKey) jksKeyStore.getKey(alias, password.toCharArray());
        
        if (certChain == null || privateKey == null) {
            throw new IllegalArgumentException("Certificate or private key not found for alias: " + alias);
        }
        
        // Create PKCS12 keystore for client (Spring Boot)
        createClientKeystore(certChain, privateKey, password, outputDir);
        
        // Create truststore with CA certificates
        createTruststore(certChain, password, outputDir);
        
        // Export certificates to PEM format for Redis
        exportToPemFormat(certChain, privateKey, outputDir);
        
        // Create configuration files
        createConfigurationFiles(password, outputDir);
        
        System.out.println("✅ JKS conversion completed successfully!");
        System.out.println("📁 Files created in: " + outputDir);
    }
    
    private static void createClientKeystore(Certificate[] certChain, PrivateKey privateKey, 
                                           String password, String outputDir) 
            throws KeyStoreException, IOException, NoSuchAlgorithmException, CertificateException {
        
        // Create PKCS12 keystore
        KeyStore pkcs12KeyStore = KeyStore.getInstance("PKCS12");
        pkcs12KeyStore.load(null, null);
        
        // Add private key and certificate chain
        pkcs12KeyStore.setKeyEntry("venafi-client", privateKey, password.toCharArray(), certChain);
        
        // Save to file
        try (FileOutputStream fos = new FileOutputStream(outputDir + "venafi-client-keystore.p12")) {
            pkcs12KeyStore.store(fos, password.toCharArray());
        }
        
        System.out.println("✅ Created client keystore: venafi-client-keystore.p12");
    }
    
    private static void createTruststore(Certificate[] certChain, String password, String outputDir) 
            throws KeyStoreException, IOException, NoSuchAlgorithmException, CertificateException {
        
        // Create truststore
        KeyStore trustStore = KeyStore.getInstance("PKCS12");
        trustStore.load(null, null);
        
        // Add all certificates in chain to truststore
        for (int i = 0; i < certChain.length; i++) {
            String alias = "ca-cert-" + i;
            if (i == 0) {
                alias = "venafi-server-cert"; // First cert is usually the server cert
            }
            trustStore.setCertificateEntry(alias, certChain[i]);
        }
        
        // Save truststore
        try (FileOutputStream fos = new FileOutputStream(outputDir + "venafi-truststore.p12")) {
            trustStore.store(fos, password.toCharArray());
        }
        
        System.out.println("✅ Created truststore: venafi-truststore.p12");
    }
    
    private static void exportToPemFormat(Certificate[] certChain, PrivateKey privateKey, String outputDir) 
            throws IOException, CertificateException {
        
        // Export server certificate to PEM
        try (FileWriter writer = new FileWriter(outputDir + "venafi-server-cert.pem")) {
            writer.write("-----BEGIN CERTIFICATE-----\n");
            writer.write(Base64.getMimeEncoder(64, "\n".getBytes()).encodeToString(certChain[0].getEncoded()));
            writer.write("\n-----END CERTIFICATE-----\n");
        }
        
        // Export private key to PEM
        try (FileWriter writer = new FileWriter(outputDir + "venafi-server-key.pem")) {
            writer.write("-----BEGIN PRIVATE KEY-----\n");
            writer.write(Base64.getMimeEncoder(64, "\n".getBytes()).encodeToString(privateKey.getEncoded()));
            writer.write("\n-----END PRIVATE KEY-----\n");
        }
        
        // Export CA chain to PEM
        try (FileWriter writer = new FileWriter(outputDir + "venafi-ca-chain.pem")) {
            for (int i = 1; i < certChain.length; i++) { // Skip first cert (server cert)
                writer.write("-----BEGIN CERTIFICATE-----\n");
                writer.write(Base64.getMimeEncoder(64, "\n".getBytes()).encodeToString(certChain[i].getEncoded()));
                writer.write("\n-----END CERTIFICATE-----\n");
            }
            // If no CA chain, use server cert as CA
            if (certChain.length == 1) {
                writer.write("-----BEGIN CERTIFICATE-----\n");
                writer.write(Base64.getMimeEncoder(64, "\n".getBytes()).encodeToString(certChain[0].getEncoded()));
                writer.write("\n-----END CERTIFICATE-----\n");
            }
        }
        
        System.out.println("✅ Created PEM files for Redis");
    }
    
    private static void createConfigurationFiles(String password, String outputDir) throws IOException {
        
        // Create application.properties
        try (FileWriter writer = new FileWriter(outputDir + "../application-venafi.properties")) {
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
            writer.write("# Connection timeout\n");
            writer.write("redis.timeout=5000\n");
        }
        
        // Create Redis configuration
        String currentDir = System.getProperty("user.dir");
        try (FileWriter writer = new FileWriter(outputDir + "redis-venafi-ssl.conf")) {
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
        
        System.out.println("✅ Created configuration files");
    }
}
```

### **Option 2: Online Tools (Use with Caution)**

**⚠️ WARNING: Only use trusted tools and never upload production certificates to public websites!**

For development/testing only:
- **SSL Converter Tools**: Some online SSL converters can convert JKS to PKCS12
- **Certificate Viewers**: To examine certificate contents
- **Always verify security** of any online tool before use

### **Option 3: Install Portable Tools**

If you can download tools but not install system-wide:

#### **Portable OpenSSL:**
- Download portable OpenSSL for Windows
- Extract to local directory
- Use relative path: `.\openssl\bin\openssl.exe`

#### **Portable Java:**
- Download portable JDK/JRE
- Use bundled keytool: `.\portable-java\bin\keytool.exe`

### **Option 4: IDE-Based Solutions**

#### **IntelliJ IDEA:**
1. Open "File" → "Project Structure"
2. Go to "Modules" → "Dependencies"
3. Add keystore through GUI
4. Export/convert through IDE tools

#### **Eclipse:**
1. Use "Security" perspective
2. Import JKS certificate
3. Export to different formats

### **Option 5: PowerShell Script (Windows)**

If you have PowerShell but no Java tools:

```powershell
# PowerShell script to help with certificate conversion
# This requires .NET Framework certificate classes

Add-Type -AssemblyName System.Security

function Convert-JksCertificate {
    param(
        [string]$JksPath,
        [string]$Password,
        [string]$OutputDir
    )
    
    # Note: This is a simplified approach
    # You might need additional .NET certificate libraries
    
    Write-Host "PowerShell certificate conversion is limited."
    Write-Host "Recommended: Use Java code approach instead."
}
```

## 🎯 **Recommended Approach: Java Code**

### **Step 1: Create the Converter**

Add the `JksConverter.java` class to your project:

```java
// Add to src/main/java/com/example/redisapp/util/JksConverter.java
// (Use the complete code from above)
```

### **Step 2: Run the Converter**

```java
public static void main(String[] args) {
    try {
        JksConverter.convertJksToPkcs12(
            "C:/path/to/your-venafi-cert.jks",     // Update with your JKS path
            "your_actual_password",                 // Update with your password
            "your_cert_alias",                     // Update with your alias
            "src/main/resources/ssl/"              // Output directory
        );
    } catch (Exception e) {
        e.printStackTrace();
    }
}
```

### **Step 3: Update Configuration**

Use the generated `application-venafi.properties`:

```properties
# Copy generated properties to your main application.properties
redis.ssl.enabled=true
redis.ssl.keystore.path=classpath:ssl/venafi-client-keystore.p12
redis.ssl.keystore.password=your_password
redis.ssl.truststore.path=classpath:ssl/venafi-truststore.p12
redis.ssl.truststore.password=your_password
```

## 🔍 **Finding Your Certificate Alias**

If you don't know your certificate alias, use this Java code:

```java
public static void listJksAliases(String jksPath, String password) {
    try {
        KeyStore keyStore = KeyStore.getInstance("JKS");
        try (FileInputStream fis = new FileInputStream(jksPath)) {
            keyStore.load(fis, password.toCharArray());
        }
        
        System.out.println("Aliases in JKS file:");
        Enumeration<String> aliases = keyStore.aliases();
        while (aliases.hasMoreElements()) {
            String alias = aliases.nextElement();
            System.out.println("- " + alias);
            
            if (keyStore.isKeyEntry(alias)) {
                System.out.println("  (Contains private key)");
            }
            if (keyStore.isCertificateEntry(alias)) {
                System.out.println("  (Contains certificate)");
            }
        }
    } catch (Exception e) {
        e.printStackTrace();
    }
}
```

## 📋 **What You'll Get**

After running the Java converter:

```
src/main/resources/ssl/
├── venafi-client-keystore.p12    # For Spring Boot
├── venafi-truststore.p12         # For Spring Boot
├── venafi-server-cert.pem        # For Redis
├── venafi-server-key.pem         # For Redis
├── venafi-ca-chain.pem           # CA certificates
└── redis-venafi-ssl.conf         # Redis configuration
```

## ✅ **Advantages of Java Code Approach**

- ✅ **No external dependencies** - Uses built-in Java libraries
- ✅ **Platform independent** - Works on Windows, Linux, Mac
- ✅ **Integrated with your project** - Part of your codebase
- ✅ **Customizable** - Modify as needed
- ✅ **Secure** - No external tools or uploads required

This Java-based approach gives you complete control over the conversion process without requiring any external command-line tools!
