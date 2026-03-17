# Grafana Cloud PDC Agent + MongoDB (Docker Compose)

Run [Grafana Private Data Source Connect (PDC)](https://grafana.com/docs/grafana-cloud/connect-externally-hosted/private-data-source-connect/configure-pdc) agent and MongoDB with Docker Compose so Grafana Cloud can query MongoDB on your private network. The stack also includes the **MongoDB MCP Server** so AI/LLM clients can talk to MongoDB via the [Model Context Protocol](https://modelcontextprotocol.io/).

## How PDC works

1. **PDC agent** runs on your network and opens an **outbound** SSH tunnel to Grafana Cloud (no inbound port).
2. **MongoDB** runs on the same Docker network as the agent.
3. In Grafana Cloud you add a data source, choose your **Private data source connection**, and set the URL to the host/port as seen from the agent (e.g. `mongodb:27017`).

This Compose setup matches the [official Grafana PDC configuration](https://grafana.com/docs/grafana-cloud/connect-externally-hosted/private-data-source-connect/configure-pdc).

## Prerequisites

- Docker Engine 20.10+
- Docker Compose v2.0+
- Grafana Cloud account with PDC enabled
- OpenSSH 9.2+ on the host (see [PDC scalability and security](https://grafana.com/docs/grafana-cloud/connect-externally-hosted/private-data-source-connect/scalability-and-security#openssh-92-requirement))

## 1. Get PDC credentials from Grafana Cloud

1. In Grafana Cloud go to **Connections → Private data source connections**.
2. Create a new PDC network or open an existing one.
3. Open the **Configuration Details** tab.
4. Copy the values for:
   - **token** → `GCLOUD_PDC_SIGNING_TOKEN`
   - **gcloud-hosted-grafana-id** → `GCLOUD_HOSTED_GRAFANA_ID`
   - **cluster** → `GCLOUD_PDC_CLUSTER`

## 2. Configure environment

```bash
cp .env.example .env
```

Edit `.env` and set:

- `GCLOUD_PDC_SIGNING_TOKEN` – PDC signing token (from Configuration Details).
- `GCLOUD_HOSTED_GRAFANA_ID` – Your Grafana Cloud instance ID.
- `GCLOUD_PDC_CLUSTER` – PDC cluster name.
- `MONGO_ROOT_PASSWORD` – Set a strong password for MongoDB.
- `MDB_MCP_CONNECTION_STRING` – MongoDB URI for the MCP server (e.g. local: `mongodb://admin:changeme@mongodb:27017/?directConnection=true`; use your actual password). Optional if you do not use the MCP server.

Do **not** commit `.env` (it is listed in `.gitignore`).

## 3. Start services

```bash
docker compose up -d
```

Check logs:

```bash
docker compose logs -f grafana-pdc-agent
```

When the agent is connected you should see something like:

```text
This is Grafana Private Data Source Connect!
```

## 4. Test the PDC connection in Grafana Cloud

In Grafana Cloud: **Connections → Private data source connections** → your PDC network → **Test agent connection**. You should see **Agent connected**.

## 5. Add MongoDB as a data source in Grafana Cloud

1. **Connections → Data sources → Add data source** (or **Add new data source**).
2. Choose **MongoDB** (install the MongoDB plugin if prompted).
3. Under **Private data source connection**, select your PDC network.
4. In the connection URL use the address **as seen from the PDC agent**:
   - With this Compose setup the MongoDB service name is `mongodb` and the port is `27017`, so use:
   - **URL:** `mongodb://mongodb:27017` (or `mongodb://mongodb:27017/your_database` if needed).
5. Set **Authentication** (e.g. username/password) to match your MongoDB user (e.g. `MONGO_ROOT_USERNAME` / `MONGO_ROOT_PASSWORD` from `.env`).
6. Save and test the data source.

## Services

| Service              | Image                             | Role                                                                 |
|----------------------|-----------------------------------|----------------------------------------------------------------------|
| `grafana-pdc-agent`  | `grafana/pdc-agent:latest`        | Connects outbound to Grafana Cloud; no local port exposed.           |
| `mongodb`            | `mongo:7.0`                       | Private MongoDB instance reachable via PDC at `mongodb:27017`.       |
| `mongodb-mcp-server` | `mongodb/mongodb-mcp-server:latest` | MCP server for MongoDB; HTTP transport on port 3000 for AI/LLM clients. |

## Environment variables

| Variable                     | Description                          | Where to get it                    |
|-----------------------------|--------------------------------------|------------------------------------|
| `GCLOUD_PDC_SIGNING_TOKEN`  | PDC signing token                    | Configuration Details → token     |
| `GCLOUD_HOSTED_GRAFANA_ID`  | Grafana Cloud instance ID            | Configuration Details → gcloud-hosted-grafana-id |
| `GCLOUD_PDC_CLUSTER`        | PDC cluster name                     | Configuration Details → cluster   |
| `MONGO_ROOT_USERNAME`       | MongoDB root user                    | Your choice (default: admin)       |
| `MONGO_ROOT_PASSWORD`       | MongoDB root password                | Your choice                        |
| `MONGO_DATABASE`            | Default DB                           | Optional (default: grafana_pdc)    |
| `MONGO_PORT`                | Host port for MongoDB                | Optional (default: 27017)         |
| `MDB_MCP_CONNECTION_STRING` | MongoDB URI for the MCP server       | e.g. `mongodb://admin:changeme@mongodb:27017/?directConnection=true` or Atlas `mongodb+srv://...` |
| `MDB_MCP_PORT`              | Host port for MCP HTTP transport     | Optional (default: 3000). Client URL: `http://<host>:<port>/mcp`   |

## MongoDB MCP Server

The **MongoDB MCP Server** exposes MongoDB to clients that speak the [Model Context Protocol](https://modelcontextprotocol.io/) (e.g. Cursor, Claude Desktop, or other AI tools). It runs in the same Compose stack and connects to the local MongoDB (or to MongoDB Atlas if you set the connection string accordingly).

### Configuration

- **`MDB_MCP_CONNECTION_STRING`** (in `.env`):
  - **Local MongoDB** (this stack):  
    `mongodb://admin:changeme@mongodb:27017/?directConnection=true`  
    Use the same username/password as `MONGO_ROOT_USERNAME` / `MONGO_ROOT_PASSWORD`. URL-encode any special characters in the password.
  - **MongoDB Atlas**:  
    `mongodb+srv://username:password@cluster.mongodb.net/myDatabase`
- **`MDB_MCP_PORT`** (optional): Host port for the HTTP transport. Default is `3000`. External clients connect at `http://<host>:<MDB_MCP_PORT>/mcp`.

### Connecting an MCP client

1. Ensure the stack is running: `docker compose up -d`.
2. Point your MCP client at: **`http://localhost:3000/mcp`** (or `http://<your-host>:3000/mcp` if connecting from another machine).
3. No authentication is configured by default. For production, consider running the MCP server behind auth/TLS (see [MongoDB MCP documentation](https://github.com/mongodb/mongodb-mcp-server)).

### Logs

```bash
docker compose logs -f mongodb-mcp-server
```

## Useful commands

```bash
# Start
docker compose up -d

# Logs
docker compose logs -f grafana-pdc-agent
docker compose logs -f mongodb
docker compose logs -f mongodb-mcp-server

# Stop
docker compose down

# Stop and remove volumes
docker compose down -v
```

## Restricting PDC destinations (optional)

To limit which hosts/ports the agent can open, you can add the `-ssh-option` flag with `PermitRemoteOpen`. Example: only allow MongoDB on this network:

In `docker-compose.yml`, extend the `command` for `grafana-pdc-agent` with:

```yaml
- -ssh-option
- "PermitRemoteOpen=host:mongodb:27017"
```

Adjust `host` and port if your MongoDB is at a different address from the agent.

## Troubleshooting

- **Agent not connecting**  
  Ensure the host has outbound access to:
  - `private-datasource-connect-<cluster>.grafana.net:22`
  - `private-datasource-connect-api-<cluster>.grafana.net:443`  
  Replace `<cluster>` with your `GCLOUD_PDC_CLUSTER` (as shown in the UI).

- **Data source test fails**  
  - Confirm **Private data source connection** is set to your PDC network.
  - Use the URL the agent can resolve: `mongodb:27017` (not `localhost`).
  - Check MongoDB credentials and that the user has access to the chosen database.

- **More detail in agent logs**  
  Add `-vvv` to the agent `command` in `docker-compose.yml` for verbose logging.

## References

- [Configure PDC (Grafana Cloud)](https://grafana.com/docs/grafana-cloud/connect-externally-hosted/private-data-source-connect/configure-pdc)
- [PDC agent on Docker Hub](https://hub.docker.com/r/grafana/pdc-agent)
- [PDC agent GitHub](https://github.com/grafana/pdc-agent)
- [MongoDB MCP Server](https://github.com/mongodb/mongodb-mcp-server) – Model Context Protocol server for MongoDB
- [Model Context Protocol](https://modelcontextprotocol.io/)
