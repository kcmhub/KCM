#!/bin/sh
# Runs a Kafka tool on the network of your machine, as if Kafka was installed on it
tool=$1; shift
exec docker run --rm -i --network host apache/kafka:4.4.0 "/opt/kafka/bin/$tool" "$@"
