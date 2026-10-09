# Infrastructure

Run from `infrastructure/`.

Start everything:
```
docker compose --env-file .env up
```

Start a single service:
```
docker compose --env-file .env up stock-collector-db stock-collector-db-flyway
docker compose --env-file .env down stock-collector-db stock-collector-db-flyway -v
```

``
docker compose --env-file .env up common-postgresql-db common-postgresql-db-flyway
docker compose --env-file .env down common-postgresql-db common-postgresql-db-flyway -v
``

``
docker compose --env-file .env up keycloak
docker compose --env-file .env down keycloak -v
``

``
docker compose --env-file .env up rabbitmq
docker compose --env-file .env down rabbitmq -v
``