# Java JKS Converter - Usage Guide

## 🎯 **For Users Without keytool/openssl Access**

If you can't use command-line tools but have Java/IDE access, use this pure Java solution.

## ⚡ **Quick Start (3 Steps)**

### **Step 1: Update the Converter with Your Details**

Open `src/main/java/com/example/redisapp/util/JksConverter.java` and update these lines:

```java
// *** UPDATE THESE VALUES WITH YOUR ACTUAL JKS DETAILS ***
String jksFilePath = "C:/path/to/your-venafi-cert.jks";  // ← Your JKS file path
String keystorePassword = "your_keystore_password";      // ← Your JKS password
String certificateAlias = "your_cert_alias";            // ← Your certificate alias
```

### **Step 2: Find Your Certificate Alias**

If you don't know your certificate alias, run the converter first and it will list all available aliases:

**In your IDE:**
1. Right-click on `JksConverter.java`
2. Select "Run 'JksConverter.main()'"
3. Check the output for available aliases
4. Update the `certificateAlias` value with the correct one

**Or in terminal:**
```bash
cd src/main/java
javac com/example/redisapp/util/JksConverter.java
java com.example.redisapp.util.JksConverter
```

### **Step 3: Run the Conversion**

Execute the `JksConverter` class:

**In IDE:**
- Right-click → Run 'JksConverter.main()'

**Or command line:**
```bash
./gradlew run -PmainClass=com.example.redisapp.util.JksConverter
```

## 📋 **What the Converter Does**

### **Input: Your JKS File**
```
your-venafi-cert.jks
├── Certificate (your Venafi cert)
├── Private Key
└── CA Chain (if present)
```

### **Output: Complete SSL Setup**
```
src/main/resources/ssl/
├── venafi-client-keystore.p12     # Spring Boot keystore
├── venafi-truststore.p12          # Spring Boot truststore  
├── venafi-server-cert.pem         # Redis server certificate
├── venafi-server-key.pem          # Redis server private key
├── venafi-ca-chain.pem            # CA certificates
└── redis-venafi-ssl.conf          # Redis configuration

application-venafi.properties       # Spring Boot configuration
```

## ✅ **Verification Steps**

After running the converter, you should see output like:

```
🔍 Analyzing JKS file...
📋 Available aliases in JKS file:
   - venafi-cert (Contains private key)
   - ca-cert (Contains certificate)

🔄 Converting JKS certificate...
📁 Creating output directory: src/main/resources/ssl/
📂 Loading JKS keystore...
🔑 Extracting certificate and private key...
✅ Found certificate chain with 2 certificate(s)
📋 Certificate Details:
   Subject: CN=your-server-name
   Issuer: CN=Venafi CA
   Valid from: ...
   Valid until: ...
🔐 Creating client keystore for Spring Boot...
   ✅ Created: venafi-client-keystore.p12
🔐 Creating truststore for Spring Boot...
   ✅ Created: venafi-truststore.p12
📄 Exporting to PEM format for Redis...
   ✅ Created: venafi-server-cert.pem
   ✅ Created: venafi-server-key.pem
   ✅ Created: venafi-ca-chain.pem
⚙️ Creating configuration files...
   ✅ Created: application-venafi.properties
   ✅ Created: redis-venafi-ssl.conf

🎉 JKS conversion completed successfully!
```

## 🔧 **Next Steps After Conversion**

### **1. Update Application Configuration**
```bash
# Copy generated configuration
cp application-venafi.properties src/main/resources/application.properties
```

### **2. Start Redis with SSL**
```bash
# Use generated Redis configuration
redis-server src/main/resources/ssl/redis-venafi-ssl.conf
```

### **3. Test Your Application**
```bash
# Start Spring Boot app
./gradlew bootRun

# Test Redis connection
curl -X POST http://localhost:8080/api/redis/set \
  -H "Content-Type: application/json" \
  -d '{"key":"venafi-test","value":"working"}'
```

## 🚨 **Troubleshooting**

### **Issue: "Certificate not found for alias"**
**Solution:** Run the converter first to list available aliases, then update the `certificateAlias` variable.

### **Issue: "File not found"**
**Solution:** Check the `jksFilePath` - use absolute path or ensure JKS file is in correct location.

### **Issue: "Wrong password"**
**Solution:** Verify the `keystorePassword` is correct for your JKS file.

### **Issue: "No private key found"**
**Solution:** Ensure your JKS file contains both certificate AND private key. Some JKS files only contain certificates.

## 🔍 **Verification Commands**

After conversion, verify the generated files:

### **Check generated keystores (using Java):**
```java
// Add this method to JksConverter and run it
public static void verifyGeneratedFiles(String password) {
    try {
        KeyStore ks = KeyStore.getInstance("PKCS12");
        ks.load(new FileInputStream("src/main/resources/ssl/venafi-client-keystore.p12"), 
                password.toCharArray());
        
        System.out.println("Keystore aliases:");
        Enumeration<String> aliases = ks.aliases();
        while (aliases.hasMoreElements()) {
            System.out.println("- " + aliases.nextElement());
        }
    } catch (Exception e) {
        e.printStackTrace();
    }
}
```

### **Check file sizes:**
```bash
# All files should have content (> 0 bytes)
ls -la src/main/resources/ssl/
```

### **Check PEM format:**
```bash
# Should start with -----BEGIN CERTIFICATE-----
head -5 src/main/resources/ssl/venafi-server-cert.pem
```

## 💡 **Benefits of Java Converter**

✅ **No external tools required** - Pure Java solution  
✅ **IDE integration** - Run directly from your development environment  
✅ **Platform independent** - Works on Windows, Linux, Mac  
✅ **Customizable** - Modify the code as needed  
✅ **Secure** - No file uploads or external dependencies  
✅ **Complete setup** - Generates all necessary files and configurations  

## 📞 **Need Help?**

If you encounter issues:

1. **Check the console output** - The converter provides detailed logging
2. **Verify your JKS file** - Ensure it contains both certificate and private key
3. **Test with different alias** - Some JKS files have multiple aliases
4. **Check file permissions** - Ensure you can write to the output directory

The Java converter gives you complete control over the JKS conversion process without requiring any external command-line tools!
