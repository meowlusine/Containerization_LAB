#!/usr/bin/env bash
set -euo pipefail

. scripts/course-env.sh
. release.env

# 1. Démarrage de PostgreSQL sur le réseau privé (aucun port hôte publié)
docker run -d \
  --name postgres \
  --network td03-private \
  --label course.lab=TD03 \
  --label course.environment=course-lab \
  --memory=512m --cpus=1.0 \
  -v docker-delivery_pgdata:/var/lib/postgresql/data \
  -v td03-secret-vol:/run/secrets:ro \
  -v "$(pwd)/db/init:/docker-entrypoint-initdb.d:ro" \
  -e POSTGRES_PASSWORD_FILE=/run/secrets/postgres_password.txt \
  -e POSTGRES_USER=app \
  -e POSTGRES_DB=delivery \
  postgres:16-alpine

# Attente de la disponibilité de PostgreSQL
echo "Attente de PostgreSQL..."
until docker exec postgres pg_isready -U app -d delivery >/dev/null 2>&1; do
  sleep 1
done

# 2. Démarrage de l'API sur le réseau privé
docker run -d \
  --name delivery-api \
  --network td03-private \
  --label course.lab=TD03 \
  --label course.environment=course-lab \
  --memory=512m --cpus=1.0 \
  -v td03-secret-vol:/run/secrets:ro \
  -e DATABASE_HOST=postgres \
  -e DATABASE_PORT=5432 \
  -e POSTGRES_USER=app \
  -e POSTGRES_DB=delivery \
  -e POSTGRES_PASSWORD_FILE=/run/secrets/postgres_password.txt \
  "$DELIVERY_API_IMAGE"
