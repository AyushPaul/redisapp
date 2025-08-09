package com.example.redisapp.config;

import io.lettuce.core.SslOptions;
import io.lettuce.core.api.StatefulRedisConnection;
import io.lettuce.core.api.reactive.RedisReactiveCommands;
import io.lettuce.core.resource.ClientResources;
import io.lettuce.core.resource.DefaultClientResources;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.data.redis.connection.RedisStandaloneConfiguration;
import org.springframework.data.redis.connection.lettuce.LettuceClientConfiguration;
import org.springframework.data.redis.connection.lettuce.LettuceConnectionFactory;
import org.springframework.data.redis.core.ReactiveRedisTemplate;
import org.springframework.data.redis.serializer.RedisSerializationContext;
import org.springframework.data.redis.serializer.StringRedisSerializer;

import java.io.File;
import java.time.Duration;

@Configuration
public class RedisConfig {

    @Value("${redis.host:localhost}")
    private String redisHost;

    @Value("${redis.port:6379}")
    private int redisPort;

    @Value("${redis.database:0}")
    private int database;

    @Value("${redis.password:}")
    private String password;

    @Value("${redis.ssl.enabled:false}")
    private boolean sslEnabled;

    @Value("${redis.ssl.keystore.path:}")
    private String keystorePath;

    @Value("${redis.ssl.keystore.password:}")
    private String keystorePassword;

    @Value("${redis.ssl.truststore.path:}")
    private String truststorePath;

    @Value("${redis.ssl.truststore.password:}")
    private String truststorePassword;

    @Value("${redis.timeout:5000}")
    private long timeoutMs;

    @Bean
    public ClientResources clientResources() {
        return DefaultClientResources.builder()
                .ioThreadPoolSize(4)
                .computationThreadPoolSize(4)
                .build();
    }

    @Bean
    public LettuceConnectionFactory lettuceConnectionFactory() {
        RedisStandaloneConfiguration redisStandaloneConfiguration = new RedisStandaloneConfiguration();
        redisStandaloneConfiguration.setHostName(redisHost);
        redisStandaloneConfiguration.setPort(redisPort);
        redisStandaloneConfiguration.setDatabase(database);
        
        if (!password.isEmpty()) {
            redisStandaloneConfiguration.setPassword(password);
        }

        LettuceClientConfiguration.LettuceClientConfigurationBuilder clientConfigBuilder = 
                LettuceClientConfiguration.builder()
                        .commandTimeout(Duration.ofMillis(timeoutMs))
                        .clientResources(clientResources());

        if (sslEnabled) {
            SslOptions.Builder sslOptionsBuilder = SslOptions.builder();
            
            if (!keystorePath.isEmpty()) {
                sslOptionsBuilder.keystore(new File(keystorePath), keystorePassword.toCharArray());
            }
            
            if (!truststorePath.isEmpty()) {
                sslOptionsBuilder.truststore(new File(truststorePath), truststorePassword);
            }

            clientConfigBuilder.useSsl();
        }

        LettuceConnectionFactory factory = new LettuceConnectionFactory(
                redisStandaloneConfiguration, 
                clientConfigBuilder.build()
        );
        
        factory.setEagerInitialization(true);
        return factory;
    }

    @Bean
    public ReactiveRedisTemplate<String, String> reactiveRedisTemplate(LettuceConnectionFactory connectionFactory) {
        RedisSerializationContext<String, String> serializationContext = RedisSerializationContext
                .<String, String>newSerializationContext()
                .key(StringRedisSerializer.UTF_8)
                .value(StringRedisSerializer.UTF_8)
                .hashKey(StringRedisSerializer.UTF_8)
                .hashValue(StringRedisSerializer.UTF_8)
                .build();

        return new ReactiveRedisTemplate<>(connectionFactory, serializationContext);
    }

    @Bean  
    @SuppressWarnings("unchecked")
    public RedisReactiveCommands<String, String> redisReactiveCommands(LettuceConnectionFactory connectionFactory) {
        StatefulRedisConnection<String, String> connection = 
            (StatefulRedisConnection<String, String>) connectionFactory.getConnection().getNativeConnection();
        return connection.reactive();
    }
}
