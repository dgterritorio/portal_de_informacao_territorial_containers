# PoInT Kubernetes (k3s) Deployment - PRD Environment

**Version:** 1.0  
**Last Updated:** 2026-06-17

This is the documentation for deploying the PoInT (Portal de Informação Territorial) platform on the **PRD (Production)** environment using Kubernetes (k3s).

---

## Table of Contents

1. [Overview](#overview)
2. [PRD vs STG Differences](#prd-vs-stg-differences)
3. [Architecture](#architecture)
4. [Prerequisites](#prerequisites)
5. [Deployment](#deployment)
6. [Service Access](#service-access)
7. [PostgreSQL on Metal](#postgresql-on-metal)
8. [Configuration](#configuration)
9. [Troubleshooting](#troubleshooting)

---

## Overview

The PoInT PRD environment is deployed on a single Ubuntu VM (192.168.2.39) running k3s, with PostgreSQL running directly on the host ("on metal") rather than as a k3s pod.

### Key Characteristics

| Property | Value |
|----------|-------|
| **Domain** | `point.dgterritorio.gov.pt` |
| **VM IP** | `192.168.2.39` |
| **PostgreSQL** | On metal (not in k3s) |
| **Keycloak Mode** | Production (`start`, not `start-dev`) |
| **TLS** | Real CA certificate |
| **HTTP Basic Auth** | None (public production site) |
| **Secrets** | Placeholder `CHANGE_ME_PRD` values — must be replaced before deploy |

---

## PRD vs STG Differences

| Aspect | STG | PRD |
|--------|-----|-----|
| **Domain** | `prepoint.dgterritorio.gov.pt` | `point.dgterritorio.gov.pt` |
| **VM IP** | `193.137.94.74` | `192.168.2.39` |
| **PostgreSQL** | In k3s cluster (2 pods) | On metal (single instance with pgvector) |
| **Keycloak** | `start-dev` mode | `start` mode (production) |
| **TLS** | Self-signed / pre-issued cert | Real CA cert from `/home/idryl/cert/` |
| **HTTP Basic Auth** | Enabled on Nginx | Removed (public site) |
| **Secrets** | Pre-populated values | `CHANGE_ME_PRD` placeholders |
| **PVCs** | postgres-data, crawler-pgdata included | Removed (DB on metal) |

---

## Architecture

```
Internet
    ↓
point.dgterritorio.gov.pt (192.168.2.39)
    ↓
Traefik Ingress (SSL termination)
    ↓
Nginx Reverse Proxy (ClusterIP)
    ├── / → point-web:3000
    ├── /backoffice → point-backoffice:3001
    ├── /api → point-integration-service:8081
    ├── /auth → keycloak:8080
    ├── /grafana → grafana:3000
    └── /prometheus → prometheus:9090

PostgreSQL on Metal (192.168.2.39:5432)
    ├── DB: point       (main app)
    ├── DB: keycloak    (auth)
    ├── DB: umami       (analytics)
    └── DB: siteindex   (vector search, pgvector enabled)

In-Cluster Services (k3s)
    ├── redis:6379
    └── loki:3100
```

---

## Prerequisites

### VM Setup

1. Ubuntu 22.04+ VM at `192.168.2.39`
2. k3s installed and running
3. PostgreSQL 16 + pgvector installed on metal
4. Real CA TLS certificates at `/home/idryl/cert/certificado.pem` and `/home/idryl/cert/private.pem`

### Software on the VM

```bash
# Install k3s with world-readable kubeconfig (so non-root users can use kubectl)
curl -sfL https://get.k3s.io | sh -s - --write-kubeconfig-mode 644

# Verify kubectl works as non-root
kubectl get nodes
```

Or use the automated script:

```bash
cd prd
sudo ./scripts/setup-k3s.sh
```

---

## Deployment

### Step 1: Setup PostgreSQL on Metal

```bash
cd prd
sudo ./scripts/setup-postgres-metal.sh
```

This installs PostgreSQL 16 with pgvector and creates the 4 databases (point, keycloak, umami, siteindex).

### Step 2: Update Secrets

Edit `base/secrets/secrets.yaml` and replace all `CHANGE_ME_PRD` values with real production passwords.

### Step 3: Create TLS Secret

```bash
./scripts/add-ssl-certs.sh
```

This reads the real CA certificates from `/home/idryl/cert/` and creates the `nginx-tls` Kubernetes secret.

### Step 4: Create GHCR Secret

```bash
./scripts/create-ghcr-secret.sh
```

Enter your GitHub username and PAT with `read:packages` scope.

### Step 5: Deploy All Services

```bash
./scripts/deploy-all.sh
```

This deploys all services in the correct order, skipping in-cluster PostgreSQL (since it runs on metal).

### Step 6: Verify

```bash
kubectl get pods -n point
kubectl get services -n point
```

---

## Service Access

### Via Public URL

**Main Entry Point:** https://point.dgterritorio.gov.pt

| Path | Service | Description |
|------|---------|-------------|
| **/** | Point Web | Public portal |
| **/backoffice** | Point Backoffice | Admin portal (Keycloak auth) |
| **/api** | Integration Service | REST API |
| **/auth** | Keycloak | Authentication server |
| **/grafana** | Grafana | Monitoring dashboard |
| **/prometheus** | Prometheus | Metrics server |

### PostgreSQL on Metal

| Database | JDBC URL | Used By |
|----------|----------|---------|
| `point` | `jdbc:postgresql://192.168.2.39:5432/point` | point-integration-service |
| `keycloak` | `jdbc:postgresql://192.168.2.39:5432/keycloak` | Keycloak |
| `umami` | `jdbc:postgresql://192.168.2.39:5432/umami` | Umami analytics |
| `siteindex` | `jdbc:postgresql://192.168.2.39:5432/siteindex` | point-intelligence (pgvector) |

### Traefik Ingress Architecture

In PRD, the k3s built-in Traefik ingress controller handles external traffic on ports 80 and 443. It routes requests to the Nginx service (ClusterIP) based on the Kubernetes Ingress resource defined in `ingress/ingress.yaml`.

**Traffic flow:**

```
Internet (DNS: point.dgterritorio.gov.pt → 192.168.2.39)
    ↓
Traefik Ingress Controller (host ports 80/443)
    ├── HTTP :80  → redirects to HTTPS :443
    └── HTTPS :443 → TLS termination using nginx-tls secret
         ↓
    Kubernetes Ingress resource (ingress.yaml)
         ↓ (routes host: point.dgterritorio.gov.pt)
    Nginx Service (ClusterIP :443)
         ↓
    Nginx Pod (path-based routing)
         ├── / → point-web:3000
         ├── /backoffice → point-backoffice:3001
         ├── /api → point-integration-service:8081
         ├── /auth → keycloak:8080
         ├── /umami → umami:3000
         ├── /grafana → grafana:3000
         └── /prometheus → prometheus:9090
```

**Key points:**

- **k3s must be installed WITHOUT `--disable traefik`** — Traefik is enabled by default in k3s. The `setup-k3s.sh` script does not disable it.
- **UFW must allow ports 80 and 443** — The `setup-k3s.sh` script adds these rules automatically.
- **The Nginx service is ClusterIP** — It is only accessible within the cluster. Traefik routes external traffic to it.
- **TLS certificates** — Stored in the `nginx-tls` Kubernetes secret, created by `add-ssl-certs.sh` from the files at `/home/idryl/cert/`.
- **The Ingress resource** (`ingress.yaml`) defines the routing rule: host `point.dgterritorio.gov.pt` → service `nginx` on port 443.

---

## PostgreSQL on Metal

### Why PostgreSQL on Metal?

In the PRD environment, PostgreSQL runs directly on the Ubuntu VM host instead of as a k3s pod. This provides:

- **Better performance**: No container overhead for database I/O
- **Simpler backups**: Direct access to `pg_dump` and filesystem
- **Easier maintenance**: Standard PostgreSQL administration tools
- **pgvector support**: Single instance with pgvector extension for vector search

### Database Consolidation

The STG environment runs two separate PostgreSQL instances in k3s:
1. `postgres` — main database (point, keycloak, umami)
2. `point-intelligence-db` — pgvector database (siteindex)

In PRD, these are consolidated into a single PostgreSQL instance on metal with pgvector enabled on the `siteindex` database.

### Installation (Manual Steps)

If you prefer to install manually instead of using the automated script:

```bash
# 1. Add the PostgreSQL APT repository (modern keyring method)
sudo apt-get update
sudo apt-get install -y wget gnupg2 lsb-release

# Download the signing key into the keyring (NOT the deprecated apt-key add)
sudo sh -c 'wget --quiet -O - https://www.postgresql.org/media/keys/ACCC4CF8.asc | \
  gpg --dearmor -o /usr/share/keyrings/postgresql-archive-keyring.gpg'

# Add the repository with signed-by reference
echo "deb [signed-by=/usr/share/keyrings/postgresql-archive-keyring.gpg] \
  http://apt.postgresql.org/pub/repos/apt $(lsb_release -cs)-pgdg main" | \
  sudo tee /etc/apt/sources.list.d/pgdg.list

# 2. Install PostgreSQL 16
sudo apt-get update
sudo apt-get install -y postgresql-16 postgresql-contrib-16

# 3. Install pgvector extension
# Option A: From the PostgreSQL APT repository (preferred)
sudo apt-get install -y postgresql-16-pgvector

# Option B: Build from source if the package is unavailable
sudo apt-get install -y build-essential git postgresql-server-dev-16
cd /tmp
git clone --branch v0.7.4 https://github.com/pgvector/pgvector.git
cd pgvector
make
sudo make install
cd /
rm -rf /tmp/pgvector

# 4. Configure PostgreSQL for k3s pod access
# Listen on all interfaces (pods connect via the cni0 bridge)
sudo sed -i "s/^#listen_addresses = 'localhost'/listen_addresses = '*'/" \
  /etc/postgresql/16/main/postgresql.conf

# Allow connections from k3s pod network
echo "# Allow connections from k3s pod network" | \
  sudo tee -a /etc/postgresql/16/main/pg_hba.conf
echo "host    all             all             10.42.0.0/16           md5" | \
  sudo tee -a /etc/postgresql/16/main/pg_hba.conf

# 5. Configure firewall
sudo ufw allow from 10.42.0.0/16 to any port 5432 proto tcp \
  comment 'k3s pods -> PostgreSQL'

# 6. Restart PostgreSQL
sudo systemctl restart postgresql
sudo systemctl enable postgresql

# 7. Create databases and users
sudo -u postgres psql -c "ALTER USER postgres WITH PASSWORD 'YOUR_PASSWORD';"

for DB in point keycloak umami siteindex; do
  sudo -u postgres psql -c "CREATE DATABASE ${DB};"
done

# Create indexer user for point-intelligence
sudo -u postgres psql -c "CREATE USER indexer WITH PASSWORD 'YOUR_INDEXER_PASSWORD';"
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE siteindex TO indexer;"

# 8. Enable pgvector on the siteindex database
sudo -u postgres psql -d siteindex -c "CREATE EXTENSION IF NOT EXISTS vector;"

# 9. Verify
sudo -u postgres psql -d siteindex -c "\dx" | grep vector
pg_isready -h 192.168.2.39 -p 5432
```

**Or use the automated script:**

```bash
cd point-applications-live/prd
sudo ./scripts/setup-postgres-metal.sh
```

The script performs all the steps above, including the connectivity test from a k3s pod.

### Backup

```bash
# Backup all databases
sudo -u postgres pg_dumpall > /backup/point-prd-$(date +%Y%m%d).sql

# Backup individual database
sudo -u postgres pg_dump point > /backup/point-$(date +%Y%m%d).sql
```

### Restore

```bash
# Restore from backup
sudo -u postgres psql < /backup/point-prd-20260617.sql
```

---

## Configuration

### ConfigMaps

| ConfigMap | Purpose |
|-----------|---------|
| `env-config` | Browser-facing URLs (domain, protocol) |
| `app-configs` | Application-level configuration |
| `postgres-init` | Reference init scripts (for metal DB setup) |

### Secrets

All secret values are set to `CHANGE_ME_PRD` placeholders. **These must be replaced before deployment.**

```bash
# Edit secrets
vim base/secrets/secrets.yaml

# Or update via kubectl after initial deploy
kubectl create secret generic point-secrets \
  --from-literal=postgres-password=<real-password> \
  --from-literal=keycloak-admin-password=<real-password> \
  ... \
  -n point --dry-run=client -o yaml | kubectl apply -f -
```

---

## Troubleshooting

### kubectl Permission Denied — Kubeconfig Not Readable

**Symptom:**

```
WARN[0000] Unable to read /etc/rancher/k3s/k3s.yaml, please start server with --write-kubeconfig-mode
error: error loading config file "/etc/rancher/k3s/k3s.yaml": open /etc/rancher/k3s/k3s.yaml: permission denied
```

**Cause:** k3s was installed without `--write-kubeconfig-mode 644`, so the kubeconfig file is only readable by root.

**Fix — Option A (recommended, if k3s is already running):**

```bash
# Make the kubeconfig world-readable
sudo chmod 644 /etc/rancher/k3s/k3s.yaml

# Verify non-root access
kubectl get nodes
```

**Fix — Option B (copy to user directory):**

```bash
mkdir -p ~/.kube
sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config
sudo chown $USER:$USER ~/.kube/config
export KUBECONFIG=~/.kube/config

# Add to shell profile for persistence
echo 'export KUBECONFIG=~/.kube/config' >> ~/.bashrc
```

**Fix — Option C (reinstall k3s with the flag):**

```bash
# Uninstall and reinstall with the correct flag
/usr/local/bin/k3s-uninstall.sh
curl -sfL https://get.k3s.io | sh -s - --write-kubeconfig-mode 644
```

### x509 Certificate Verification Error — Stale Kubeconfig or Missing TLS SAN

**Symptom:**

```
Unable to connect to the server: tls: failed to verify certificate: x509: certificate signed by unknown authority
```

**Cause:** This typically occurs after reinstalling k3s. Each k3s installation generates new CA certificates. If `~/.kube/config` still references the old CA, or if the `KUBECONFIG` environment variable is not set, kubectl fails with this error. It can also occur if k3s was installed without `--tls-san 192.168.2.39`, preventing access via the VM IP.

**Immediate Fix (no reinstall needed):**

```bash
# Remove stale ~/.kube/config that references old CA certs
rm -f ~/.kube/config

# Point kubectl to the correct kubeconfig
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

# Verify access
kubectl get nodes
```

**Full Fix (reinstall k3s with proper flags):**

```bash
# Uninstall existing k3s
/usr/local/bin/k3s-uninstall.sh

# Remove stale kubeconfig
rm -f ~/.kube/config

# Reinstall with the setup script (handles TLS SAN, KUBECONFIG, and stale config cleanup)
sudo ./scripts/setup-k3s.sh
```

**Prevention:** The `setup-k3s.sh` script automatically handles all three causes:
1. Removes stale `~/.kube/config` during reinstall
2. Adds `--tls-san 192.168.2.39` to the k3s install command
3. Adds `export KUBECONFIG=/etc/rancher/k3s/k3s.yaml` to `~/.bashrc`

**Prevention:** Always install k3s with `--write-kubeconfig-mode 644`:

```bash
curl -sfL https://get.k3s.io | sh -s - --write-kubeconfig-mode 644
```

Or use the automated script: `sudo ./scripts/setup-k3s.sh`

### Port 443 Not Accessible — Traefik Ingress Not Working

**Symptom:** Browser cannot reach `https://point.dgterritorio.gov.pt` — connection refused or timeout on port 443.

**Cause:** In PRD, the Traefik ingress controller (k3s built-in) listens on host ports 80/443 and routes traffic to the Nginx service via the Kubernetes Ingress resource. If port 443 is not accessible, one or more of these components may be missing or misconfigured.

**Diagnosis — check each layer in order:**

```bash
# 1. Is Traefik running? (should show a pod in kube-system namespace)
kubectl get pods -n kube-system -l app.kubernetes.io/name=traefik

# 2. Is Traefik listening on host ports 80/443?
sudo ss -tlnp | grep -E ':(80|443)\s'

# 3. Is the Ingress resource applied?
kubectl get ingress -n point

# 4. Does the Ingress reference the correct service?
kubectl describe ingress point-ingress -n point

# 5. Is the Nginx service running? (should be ClusterIP)
kubectl get svc nginx -n point

# 6. Is the Nginx pod running?
kubectl get pods -n point -l app=nginx

# 7. Is UFW allowing ports 80/443?
sudo ufw status | grep -E '80|443'
```

**Common fixes:**

1. **Traefik not running** — k3s was installed with `--disable traefik`. Reinstall without this flag:
   ```bash
   /usr/local/bin/k3s-uninstall.sh
   sudo ./scripts/setup-k3s.sh   # installs k3s with Traefik enabled (default)
   ```

2. **UFW blocking ports 80/443** — Add firewall rules:
   ```bash
   sudo ufw allow 80/tcp
   sudo ufw allow 443/tcp
   ```

3. **Ingress resource not applied** — Deploy it:
   ```bash
   kubectl apply -f ingress/ingress.yaml
   ```

4. **Nginx service is NodePort instead of ClusterIP** — In PRD, the Nginx service should be ClusterIP since Traefik handles external access. Check `ingress/nginx-service.yaml` and ensure `type: ClusterIP`.

5. **TLS secret missing** — Create it:
   ```bash
   ./scripts/add-ssl-certs.sh
   ```

### PostgreSQL Connection Issues

In PRD, PostgreSQL runs on the host machine ("on metal") rather than inside the k3s cluster. Pods connect to it via the host network.

```bash
# Check PostgreSQL is running on metal
systemctl status postgresql

# Test connection from the VM
psql -h 192.168.2.39 -U postgres -d point

# Check pg_hba.conf allows k3s pod network
cat /etc/postgresql/16/main/pg_hba.conf | grep 10.42
```

#### Pod-to-Metal Connectivity

k3s pods (IP range `10.42.0.0/16`) reach PostgreSQL on the host through the `cni0` bridge interface. Three things must be configured correctly:

1. **PostgreSQL must listen on all interfaces** — `listen_addresses = '*'` in `postgresql.conf`
2. **pg_hba.conf must allow the pod network** — a line like `host all all 10.42.0.0/16 md5`
3. **Firewall must allow traffic** — UFW or iptables must permit `10.42.0.0/16 → port 5432`

The `setup-postgres-metal.sh` script configures all three automatically and runs a connectivity test at the end.

**Manual connectivity test from a pod:**

```bash
# Run a temporary postgres pod and test connectivity
kubectl run pg-test --image=postgres:16-alpine --rm -i -- \
  pg_isready -h 192.168.2.39 -p 5432

# Expected output: 192.168.2.39:5432 - accepting connections
```

**If pods cannot connect, check in order:**

```bash
# 1. Is PostgreSQL listening on all interfaces?
sudo -u postgres psql -c "SHOW listen_addresses"
# Expected: *

# 2. Does pg_hba.conf allow the pod network?
grep 10.42 /etc/postgresql/16/main/pg_hba.conf
# Expected: host all all 10.42.0.0/16 md5

# 3. Is the firewall blocking traffic?
sudo ufw status | grep 5432
# Expected: 10.42.0.0/16    5432/tcp    ALLOW IN    Anywhere

# If UFW rule is missing, add it:
sudo ufw allow from 10.42.0.0/16 to any port 5432 proto tcp comment 'k3s pods -> PostgreSQL'

# 4. Can the pod reach the host at all?
kubectl run net-test --image=busybox --rm -i -- wget -q -O- http://192.168.2.39:5432 2>&1 || true
# A "Connection refused" means the network path works but PostgreSQL is not listening on that interface
# A timeout means a firewall or routing issue

# 5. Check k3s cni0 interface on the host
ip addr show cni0
# Should show an IP like 10.42.0.1 — this is the gateway pods use to reach the host
```

### Keycloak Won't Start

Keycloak in PRD uses `start` mode (not `start-dev`). This requires:
- A valid hostname configuration
- Proper HTTPS setup
- Database connectivity

Check Keycloak logs:
```bash
kubectl logs -f deployment/keycloak -n point
```

### TLS Certificate Issues

```bash
# Verify certificate files exist
ls -la /home/idryl/cert/

# Check certificate details
openssl x509 -in /home/idryl/cert/certificado.pem -noout -text

# Verify Kubernetes TLS secret
kubectl get secret nginx-tls -n point -o yaml
```

### Pod Connectivity to Metal PostgreSQL

```bash
# Test from a pod
kubectl exec -it deployment/point-integration-service -n point -- \
  pg_isready -h 192.168.2.39 -p 5432

# Check pg_hba.conf allows the k3s pod network (10.42.0.0/16)
sudo cat /etc/postgresql/16/main/pg_hba.conf
```
