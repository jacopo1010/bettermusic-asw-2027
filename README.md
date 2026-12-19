# BetterMusic

Progetto di Architettura dei Sistemi Software, A.A. 2026/27.

Il codice è nella cartella `BetterMusic/`. Tutti i comandi qui sotto si lanciano da lì.

## Componenti del gruppo

Componenti del gruppo che hanno contribuito allo sviluppo del progetto:

- Jacopo Orrù, 590450
- Sara Valletta, 589667
- Matteo Saravo, 589708

## Cosa abbiamo fatto

- **Kafka**: album, recensioni e connessioni pubblicano eventi di dominio. In modalità Kafka, recensioni e recensioni-seguite rispondono usando repliche locali, senza chiamate REST agli altri servizi.
- **Cancellazione**: nuova operazione `DELETE /recensioni/{id}`, propagata con un evento.
- **Docker**: un'immagine per servizio, un unico Compose con Consul, Kafka, PostgreSQL, i servizi e il gateway, e due istanze di recensioni-seguite.
- **PostgreSQL** (estensione): un database per servizio, ciascuno nel suo container.
- **Docker Hub**: per distribuire le immagini senza doverle ricostruire, le abbiamo pubblicate in un repository condiviso: https://hub.docker.com/repositories/asw10

## Servizi e API

*BetterMusic* è un social network per recensioni di album musicali: gli utenti seguono artisti, recensori e generi, e vedono le recensioni di ciò che seguono.

Tutto passa dal gateway su `http://localhost:8080`: il primo pezzo del percorso sceglie il servizio e viene tolto prima di inoltrare la richiesta (per esempio `GET /album/album/1` diventa `GET /album/1` sul servizio album).

| Servizio | Prefisso sul gateway | Operazioni |
| --- | --- | --- |
| album | `/album` | `POST /album`, `GET /album`, `GET /album/{id}`, `GET /cercaalbum?titolo=…&artista=…`, `GET /cercaalbum/artista/{artista}`, `GET /cercaalbum/genere/{genere}` |
| recensioni | `/recensioni` | `POST /recensioni`, `GET /recensioni`, `GET /recensioni/{id}`, `DELETE /recensioni/{id}` (nuova), `GET /cercarecensioni/album/{idAlbum}`, `GET /cercarecensioni/recensore/{recensore}` |
| connessioni | `/connessioni` | `POST /connessioni`, `GET /connessioni`, `GET /connessioni/{utente}`, `GET /connessioni/{utente}/{ruolo}`, `DELETE /connessioni` |
| recensioni-seguite | `/recensioni-seguite` | `GET /recensioniseguite/{utente}` |

Una connessione è una terna utente-seguito-ruolo, con ruolo `ARTISTA`, `RECENSORE` oppure `GENERE`. Le operazioni che restituiscono più recensioni le danno in formato breve (sunto senza testo).

## Scelte progettuali

### Eventi

| Topic | Chi pubblica | Eventi | Chiave del messaggio |
| --- | --- | --- | --- |
| `album-event-channel` | album | `AlbumCreatoEvent` | nessuna |
| `recensioni-event-channel` | recensioni | `RecensioneCreataEvent`, `RecensioneCancellataEvent` | id della recensione |
| `connessioni-event-channel` | connessioni | `ConnessioneCreataEvent`, `ConnessioneCancellataEvent` | utente |

- Le classi evento stanno nei moduli `*-api`, quindi produttore e consumatore usano la stessa classe. Ogni topic ha un'interfaccia comune (`AlbumDomainEvent`, `RecensioniDomainEvent`, `ConnessioniDomainEvent`) e il listener distingue il tipo di evento con `instanceof`.
- Gli eventi contengono tutti i dati dell'entità (per esempio album: id, titolo, artista, generi), così il consumatore non deve chiedere altro.
- Gli album nell'API si creano soltanto, quindi per gli album basta un evento.
- La chiave fa finire nella stessa partizione tutti gli eventi della stessa recensione, o dello stesso utente per le connessioni. In questo modo una creazione e la cancellazione successiva arrivano sempre in quest'ordine.
- Gli eventi vengono pubblicati sempre, in entrambe le modalità: cambia solo chi li legge. Per questo si passa da REST a Kafka solo con la configurazione.

### Repliche

| Servizio | Replica | Aggiornata da | Serve per |
| --- | --- | --- | --- |
| recensioni | album (id, titolo, artista, generi) | eventi degli album | trovare l'album da titolo e artista quando si crea una recensione |
| recensioni-seguite | album | eventi degli album | album per artista e per genere |
| recensioni-seguite | recensioni (id, recensore, idAlbum, sunto) | eventi delle recensioni | le recensioni seguite sono in formato breve: il testo non serve |
| recensioni-seguite | connessioni | eventi delle connessioni | chi segue cosa |

- Ogni evento si applica con un salvataggio per id: se un evento arriva due volte il risultato non cambia.
- La versione Kafka di recensioni-seguite fa gli stessi passi di quella REST, ma sui repository locali. Il collegamento tra connessioni, album e recensioni si fa al momento della richiesta, quindi non importa l'ordine di arrivo tra topic diversi: una recensione arrivata prima del suo album viene salvata e compare appena arriva l'album.
- La versione si sceglie con due proprietà:

| Proprietà | REST | Kafka |
| --- | --- | --- |
| `asw.recensioniseguiteservice.implementation` | `RecensioniSeguiteServiceRestBasedImpl` | `RecensioniSeguiteServiceKafkaBasedImpl` |
| `asw.recensioniservice.implementation` | `RecensioniServiceRestBasedImpl` | `RecensioniServiceKafkaBasedImpl` |

- **Consumer group**: recensioni-seguite usa il gruppo fisso `recensioni-seguite`. Le sue due istanze condividono lo stesso database, quindi Kafka divide le partizioni tra loro e ogni evento viene applicato una volta sola. Con `auto-offset-reset: earliest` un servizio avviato dopo ricostruisce la replica leggendo i topic dall'inizio.

### Cancellazioni

- **Connessioni**: il `DELETE /connessioni` già esistente pubblica `ConnessioneCancellataEvent`, e la replica cancella la connessione per id.
- **Recensioni**: `DELETE /recensioni/{id}` risponde 200 con la recensione cancellata, oppure 404 se non esiste (in quel caso non pubblica nulla). Se la trova, pubblica `RecensioneCancellataEvent` e le repliche la cancellano per id.
- Il DELETE fa parte del servizio recensioni, quindi funziona in entrambe le versioni. In REST recensioni-seguite vede subito la cancellazione, perché interroga i dati veri.
- Cancellare per id una recensione che nella replica non c'è non fa nulla, quindi un evento duplicato è innocuo.

### PostgreSQL e Docker

- Quattro container `postgres:17`, uno per servizio con database. Sull'host le tabelle si ricreano a ogni avvio (`ddl-auto: create-drop`), coerente con Kafka che riparte vuoto.
- In Docker invece `ddl-auto` è `update`: le due istanze di recensioni-seguite condividono il database e con `create-drop` una cancellerebbe le tabelle dell'altra.
- Cinque immagini nostre (`eclipse-temurin:21-jdk` più il jar del servizio). Consul, Kafka e PostgreSQL usano le immagini ufficiali.
- In `docker-compose-app.yml` la configurazione passa solo da variabili d'ambiente (indirizzi di Consul, Kafka e database), così gli `application.yml` restano validi per l'esecuzione sull'host.
- Il container `kafka-init` crea i tre topic, con 4 partizioni, prima che partano i servizi.
- Dall'esterno è raggiungibile solo il gateway (porta 8080). La 8500 di Consul è pubblicata solo per vederne l'interfaccia.

## Come eseguire

Servono Java 21, Docker, `curl` e `jq`.

```bash
./gradlew build
```

### Sull'host

```bash
./start-consul.sh
./start-postgres.sh

# versione REST
./start-bettermusic.sh

# versione Kafka
ASW_RECENSIONISEGUITESERVICE_IMPLEMENTATION=RecensioniSeguiteServiceKafkaBasedImpl \
ASW_RECENSIONISERVICE_IMPLEMENTATION=RecensioniServiceKafkaBasedImpl \
./start-bettermusic.sh
```

`start-bettermusic.sh` riavvia anche Kafka con i topic vuoti.

Test (con Consul e PostgreSQL già avviati; gli script riavviano l'applicazione da soli):

```bash
./run-test-minimale.sh rest                    # oppure kafka
./run-test-cancellazione-recensioni.sh rest    # oppure kafka
```

Arresto:

```bash
./stop-bettermusic.sh
./stop-postgres.sh
./stop-consul.sh
docker compose -f kafka/docker/docker-compose.yml down -v
```

### In Docker

Prima va fermata la versione sull'host, che usa le stesse porte (8080 e 8500).

```bash
# costruire i jar e le immagini
./build-bettermusic-docker.sh
# oppure scaricare le immagini già pubblicate su Docker Hub
docker compose -f docker-compose-app.yml pull

# avvio (riparte sempre da database e topic vuoti)
./start-bettermusic-docker.sh rest     # oppure kafka

# prova (prima aspettare che i servizi siano verdi su http://localhost:8500:
# finché non si sono registrati su Consul il gateway risponde 503)
./do-init-bettermusic-db.sh
./run-sample-queries.sh

# arresto (azzera anche Kafka e i database)
./stop-bettermusic-docker.sh
```

Test in Docker: gli stessi due test dell'host, con gli stessi conteggi. Ogni script riavvia da solo l'applicazione con database e topic vuoti, aspetta che su Consul ci siano le due istanze di recensioni-seguite e alla fine lascia l'applicazione attiva:

```bash
./run-test-minimale-docker.sh rest                    # oppure kafka
./run-test-cancellazione-recensioni-docker.sh rest    # oppure kafka
```

Per controllare che su Consul ci siano due istanze di recensioni-seguite:

```bash
curl -s "localhost:8500/v1/health/service/recensioni-seguite?passing" | jq length   # atteso: 2
```

## Limiti noti

- **Doppia scrittura**: un servizio salva nel database e poi pubblica l'evento. Se la pubblicazione fallisce, l'evento si perde. La soluzione completa sarebbe il pattern Transactional Outbox.
- **Consistenza eventuale**: dopo una scrittura le repliche si aggiornano con qualche istante di ritardo. Per questo i test in modalità Kafka aspettano qualche secondo dopo ogni passo.
- **Album non ancora replicato**: nella versione Kafka di recensioni, creare una recensione per un album che non è ancora arrivato nella replica dà errore 500. La versione REST si comporta allo stesso modo con un album inesistente.
