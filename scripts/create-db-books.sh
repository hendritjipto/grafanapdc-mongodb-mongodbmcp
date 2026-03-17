#!/usr/bin/env bash
# Create MongoDB database "books". Run from repo root or docker/.
# Usage: ./scripts/create-db-books.sh   OR   bash docker/scripts/create-db-hendri.sh

set -e
cd "$(dirname "$0")/../.."
source .env 2>/dev/null || true

CONTAINER="${MONGO_CONTAINER:-pdc-mongodb}"
USER="${MONGO_ROOT_USERNAME:-admin}"
PASS="${MONGO_ROOT_PASSWORD:-changeme}"

docker exec "$CONTAINER" mongosh -u "$USER" -p "$PASS" --authenticationDatabase admin --eval "
  db.getSiblingDB('books').createCollection('_init');
  print('Database books created.');
"
