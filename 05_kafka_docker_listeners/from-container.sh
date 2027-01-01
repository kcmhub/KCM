#!/bin/sh
# Runs a Kafka tool in a container, next to the broker, on the kafka-net network
tool=$1; shift
exec docker run --rm -i --network kafka-net apache/kafka:4.4.0 "/opt/kafka/bin/$tool" "$@"
