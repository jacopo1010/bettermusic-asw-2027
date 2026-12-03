# Dockerfile del servizio connessioni (modello del corso)

# Immagine di base con il JDK 21, la stessa versione di Java usata dal progetto (toolchain Gradle)
FROM eclipse-temurin:21-jdk

# Copia nell'immagine il jar eseguibile costruito sull'host con ./gradlew build
# (niente build multi-stage: Gradle non gira dentro il container)
ADD build/libs/connessioni.jar connessioni.jar

# Porta su cui ascolta il servizio nel container (impostata con SERVER_PORT=8080 nel compose)
EXPOSE 8080

# Health check del container: interroga l'endpoint di Spring Boot Actuator.
# curl è già installato nell'immagine eclipse-temurin (basata su Ubuntu).
# start-period: tempo concesso all'avvio di Spring prima di contare i fallimenti
HEALTHCHECK --start-period=30s --interval=10s CMD curl -f http://localhost:8080/actuator/health || exit 1

# Avvio del servizio con heap fissa a 128 MB, per contenere la memoria usata dai container
ENTRYPOINT ["java", "-Xmx128m", "-Xms128m", "-jar", "connessioni.jar"]
