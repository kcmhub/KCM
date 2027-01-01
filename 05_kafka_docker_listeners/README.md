# Kafka with Docker: why your client cannot connect, and the fix

[![Kafka Docker Setup: Why Your Client Can't Connect (and the Fix)](https://img.youtube.com/vi/OxaOsl3A7OE/maxresdefault.jpg)](https://www.youtube.com/watch?v=OxaOsl3A7OE)

One Kafka 4.4 broker, one compose file per step. What changes is the address Kafka gives to its clients.

| Step | File | From your laptop | From another container |
|---|---|---|---|
| 1 | `1-localhost.yml` | works (`localhost:9092`) | fails |
| 2 | `2-service-name.yml` | fails | works (`kafka:9092`) |
| 3 | `3-two-listeners.yml` | works (`localhost:29092`) | works (`kafka:9092`) |

PLAINTEXT, one node, ports on 127.0.0.1 only: for local development, not for production.

## The two scripts

Same image, same command. Only the place changes:

- `./from-laptop.sh <tool> ...` runs a Kafka tool on the network of your machine;
- `./from-container.sh <tool> ...` runs it in a container next to the broker, on `kafka-net`.

On Docker Desktop, `from-laptop.sh` needs host networking to be enabled in the settings. You can also use Kafka tools
installed on your machine.

## Step 1: it works on my laptop

```bash
docker compose -f 1-localhost.yml up -d
./from-laptop.sh kafka-topics.sh --bootstrap-server localhost:9092 --create --topic orders
./from-laptop.sh kafka-topics.sh --bootstrap-server localhost:9092 --list
./from-container.sh kafka-topics.sh --bootstrap-server kafka:9092 --list     # fails
```

```
Connection to node 1 (localhost/127.0.0.1:9092) could not be established.
```

The client reached `kafka:9092`. Kafka answered "I am at localhost:9092", and inside the container, localhost is the
container itself.

## Step 2: the quick fix that breaks the other side

```bash
docker compose -f 2-service-name.yml up -d
./from-container.sh kafka-topics.sh --bootstrap-server kafka:9092 --list     # works
./from-laptop.sh kafka-topics.sh --bootstrap-server localhost:9092 --list    # UnknownHostException: kafka
```

## Step 3: one listener per network

```bash
docker compose -f 3-two-listeners.yml up -d
echo "order 1" | ./from-laptop.sh kafka-console-producer.sh --bootstrap-server localhost:29092 --topic orders
./from-container.sh kafka-console-consumer.sh --bootstrap-server kafka:9092 --topic orders --from-beginning --max-messages 1
```

Check what Kafka advertises on each side:

```bash
./from-laptop.sh kafka-cluster.sh list-endpoints --bootstrap-server localhost:29092
./from-container.sh kafka-cluster.sh list-endpoints --bootstrap-server kafka:9092
```

## Read the error

| Message | What is wrong | Where to look |
|---|---|---|
| `node -1` (negative) | the client cannot reach the first address | `--bootstrap-server`, published port |
| `node 1` (your `node.id`) | the address Kafka gave back is not reachable | `advertised.listeners` |
| `UnknownHostException: kafka` after the first call | the name Kafka gave back is unknown here | `advertised.listeners` |

## With KCM

Start KCM with its [quick start](../00_kcm_with_docker_compose), then let it
join the network:

```bash
docker network connect kafka-net kcm-api
```

Add a cluster with the bootstrap server `kafka:9092` and press **Test connection**. KCM runs in a container, so it needs
the address of the containers, not `localhost`.

## Clean up

```bash
docker compose -f 3-two-listeners.yml down -v
```
