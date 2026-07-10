# PoInT - Portal de Informação Territorial

**PoInT** (Portal de Informação Territorial) is a comprehensive territorial information platform designed to provide integrated access to geographic and administrative data.

## 🌟 Overview

PoInT is a modern, cloud-native platform built with microservices architecture, providing:

- **Public Portal** - Citizen-facing web interface for accessing territorial information
- **Backoffice Portal** - Administrative interface for content and user management
- **REST API** - Integration service for external systems and applications
- **Content Management** - Drupal-based headless CMS for flexible content delivery
- **Authentication** - Keycloak-based identity and access management
- **Monitoring** - Complete observability stack with metrics, logs, and dashboards

## 🏗️ Architecture

### Technology Stack

**Frontend Applications:**
- **point-web** - Next.js public portal (port 3000)
- **point-backoffice** - Next.js administrative portal (port 3001)

**Backend Services:**
- **point-integration-service** - Spring Boot REST API (port 8081)
- **Keycloak** - Authentication and authorization server (port 8080)
- **Drupal 10** - Headless CMS for content management (port 80)

**Data Layer:**
- **PostgreSQL 16** - Primary relational database
- **Redis 7** - Caching and session management

**Monitoring Stack:**
- **Prometheus** - Metrics collection and alerting
- **Grafana** - Visualization and dashboards
- **Loki** - Log aggregation
- **Promtail** - Log collection

**Infrastructure:**
- **Nginx** - Reverse proxy with SSL/TLS support
- **Kubernetes (k3s)** - Container orchestration

### Architecture Diagram

```
┌─────────────────────────────────────────────────────────────┐
│                         Internet/Users                       │
└────────────────────────┬────────────────────────────────────┘
                         │
                         ▼
              ┌──────────────────────┐
              │   Nginx (HTTPS/SSL)  │
              │   Reverse Proxy      │
              └──────────┬───────────┘
                         │
         ┌───────────────┼───────────────┐
         │               │               │
         ▼               ▼               ▼
    ┌────────┐    ┌──────────┐    ┌──────────┐
    │ Point  │    │  Point   │    │   Point  │
    │  Web   │    │Backoffice│    │Integration│
    │(Next.js)│   │(Next.js) │    │  Service │
    └────┬───┘    └────┬─────┘    └────┬─────┘
         │             │               │
         │             │               │
         └─────────────┼───────────────┘
                       │
         ┌─────────────┼─────────────┐
         │             │             │
         ▼             ▼             ▼
    ┌────────┐   ┌──────────┐   ┌────────┐
    │Keycloak│   │PostgreSQL│   │ Redis  │
    │ (Auth) │   │(Database)│   │(Cache) │
    └────────┘   └──────────┘   └────────┘
         │
         ▼
    ┌────────┐
    │ Drupal │
    │  (CMS) │
    └────────┘

    Monitoring Stack:
    ┌──────────┐   ┌──────────┐   ┌──────┐
    │Prometheus│──▶│ Grafana  │◀──│ Loki │
    └──────────┘   └──────────┘   └───▲──┘
                                       │
                                  ┌────┴────┐
                                  │Promtail │
                                  └─────────┘
```

## 🚀 Quick Start

### Prerequisites

- **Docker Desktop** (for k3d) or **Linux** (for k3s)
- **kubectl** - Kubernetes CLI
- **k3d** (for local development) or **k3s** (for production)
- **8GB+ RAM** and **20GB+ storage**
- **GitHub Personal Access Token** with `read:packages` scope

### Deploy with k3d (Local Development)

```bash
# 1. Install prerequisites (macOS)
brew install docker k3d kubectl

# 2. Create k3d cluster
k3d cluster create point \
  --port "30000:30000@server:0" \
  --port "30001:30001@server:0" \
  --port "30081:30081@server:0" \
  --port "30180:30180@server:0" \
  --port "30002:30002@server:0" \
  --port "30090:30090@server:0" \
  --port "30080:30080@server:0" \
  --port "30443:30443@server:0" \
  --agents 2

# 3. Deploy the platform
cd stg
./scripts/add-ssl-certs.sh
./scripts/create-ghcr-secret.sh
./scripts/deploy-all.sh

# 4. Monitor deployment
kubectl get pods -n point -w
```

### Deploy with k3s (Production)

```bash
# 1. Install k3s
curl -sfL https://get.k3s.io | sh -

# 2. Configure kubectl
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

# 3. Deploy the platform
cd stg
./scripts/add-ssl-certs.sh
./scripts/create-ghcr-secret.sh
./scripts/deploy-all.sh
```

## 🌐 Access the Platform

### Via Nginx Reverse Proxy (Recommended)

**Main URL:** https://localhost

| Service | URL | Description |
|---------|-----|-------------|
| **Public Portal** | https://localhost/ | Citizen-facing web interface |
| **Backoffice** | https://localhost/backoffice | Administrative portal |
| **API** | https://localhost/api | REST API endpoints |
| **Authentication** | https://localhost/auth | Keycloak login (admin/admin) |
| **Monitoring** | https://localhost/grafana | Grafana dashboards (admin/admin123) |
| **Metrics** | https://localhost/prometheus | Prometheus metrics |

### Direct Access (NodePort)

| Service | URL | Port |
|---------|-----|------|
| Point Web | http://localhost:30000 | 30000 |
| Point Backoffice | http://localhost:30001 | 30001 |
| Integration API | http://localhost:30081 | 30081 |
| Keycloak | http://localhost:30180 | 30180 |
| Grafana | http://localhost:30002 | 30002 |
| Prometheus | http://localhost:30090 | 30090 |

## 📁 Repository Structure

```
point-applications-live/
├── README.md                          # This file
├── stg/                               # Staging environment
│   └── k3s/                           # Kubernetes deployment
│       ├── DOCUMENTATION.md           # Complete deployment guide
│       ├── namespace.yaml             # Kubernetes namespace
│       ├── kustomization.yaml         # Kustomize configuration
│       │
│       ├── base/                      # Base configurations
│       │   ├── configmaps/            # ConfigMaps
│       │   ├── secrets/               # Secrets
│       │   └── storage/               # PersistentVolumeClaims
│       │
│       ├── database/                  # Database services
│       │   ├── postgres/              # PostgreSQL
│       │   └── redis/                 # Redis
│       │
│       ├── monitoring/                # Monitoring stack
│       │   ├── prometheus/            # Metrics
│       │   ├── grafana/               # Dashboards
│       │   ├── loki/                  # Logs
│       │   └── promtail/              # Log collection
│       │
│       ├── auth/                      # Authentication
│       │   └── keycloak/              # Keycloak
│       │
│       ├── apps/                      # Applications
│       │   ├── point-integration-service/
│       │   ├── point-web/
│       │   ├── point-backoffice/
│       │   └── drupal/
│       │
│       ├── ingress/                   # Ingress/routing
│       │   ├── nginx-configmap.yaml
│       │   ├── nginx-deployment.yaml
│       │   ├── nginx-service.yaml
│       │   └── nodeport-services.yaml
│       │
│       └── scripts/                   # Management scripts
│           ├── deploy-all.sh          # Deploy everything
│           ├── deploy-infra.sh        # Deploy infrastructure
│           ├── deploy-apps.sh         # Deploy applications
│           ├── stop.sh                # Stop all services
│           ├── start.sh               # Start all services
│           ├── cleanup.sh             # Remove all resources
│           ├── create-ssl-certs.sh    # Create SSL certificates
│           └── create-ghcr-secret.sh  # Create GHCR secret
```

## 🛠️ Management

### Start/Stop Services

```bash
# Stop all services (preserves data)
cd stg
./scripts/stop.sh

# Start all services
./scripts/start.sh

# Force stop without confirmation
./scripts/stop.sh --force
```

### View Status

```bash
# View all pods
kubectl get pods -n point

# View all services
kubectl get svc -n point

# View logs
kubectl logs -f deployment/point-web -n point

# View resource usage
kubectl top pods -n point
```

### Update Applications

```bash
# Update to new image version
kubectl set image deployment/point-web \
  point-web=ghcr.io/integramindpt/point/point-web:v2.0.0 \
  -n point

# Restart deployment
kubectl rollout restart deployment/point-web -n point

# Monitor rollout
kubectl rollout status deployment/point-web -n point
```

### Scale Services

```bash
# Scale to 3 replicas
kubectl scale deployment point-web --replicas=3 -n point

# Scale to 0 (stop without deleting)
kubectl scale deployment point-web --replicas=0 -n point
```

## 📊 Monitoring

### Grafana Dashboards

Access Grafana at https://localhost/grafana (admin/admin123)

**Features:**
- Real-time metrics visualization
- Log aggregation and search
- Custom dashboards
- Alerting and notifications

**Quick Queries:**

```logql
# View all logs from point namespace
{namespace="point"}

# View logs from specific app
{namespace="point", app="point-web"}

# View error logs
{namespace="point"} |= "ERROR"
```

### Prometheus Metrics

Access Prometheus at https://localhost/prometheus

**Useful Queries:**

```promql
# Check if services are up
up{namespace="point"}

# Memory usage
container_memory_usage_bytes{namespace="point"}

# HTTP request rate
rate(http_server_requests_seconds_count[5m])
```

## 🔧 Configuration

### Environment Variables

Browser-facing URLs are configured in `stg/base/configmaps/env-config.yaml`:

```yaml
data:
  API_BASE_URL: "http://api.localhost"
  KEYCLOAK_URL: "http://auth.localhost"
  DOMAIN: "localhost"
  PROTOCOL: "http"
```

**For production**, update these to your actual domain:

```yaml
data:
  API_BASE_URL: "https://api.yourdomain.com"
  KEYCLOAK_URL: "https://auth.yourdomain.com"
  DOMAIN: "yourdomain.com"
  PROTOCOL: "https"
```

### Secrets

Default credentials (⚠️ **Change in production!**):

- **PostgreSQL:** `postgres` / `changeme`
- **Keycloak:** `admin` / `admin`
- **Grafana:** `admin` / `admin123`

Update secrets:

```bash
kubectl create secret generic point-secrets \
  --from-literal=postgres-password=<new-password> \
  --from-literal=keycloak-admin-password=<new-password> \
  --from-literal=grafana-admin-password=<new-password> \
  -n point --dry-run=client -o yaml | kubectl apply -f -
```

### SSL/TLS Certificates

For production, use cert-manager with Let's Encrypt:

```bash
# Install cert-manager
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.13.0/cert-manager.yaml

# Configure Let's Encrypt issuer
# See stg/DOCUMENTATION.md for details
```

## 🐛 Troubleshooting

### Common Issues

**Pods in CrashLoopBackOff:**
```bash
# Check pod details
kubectl describe pod <pod-name> -n point

# Check logs
kubectl logs <pod-name> -n point

# Check previous logs if crashed
kubectl logs <pod-name> -n point --previous
```

**Database Connection Errors:**
```bash
# Wait for PostgreSQL to be ready
kubectl wait --for=condition=ready pod -l app=postgres -n point --timeout=300s

# Test connection
kubectl exec -it deployment/postgres -n point -- \
  psql -U postgres -c "SELECT version();"
```

**Image Pull Errors:**
```bash
# Recreate GHCR secret
cd stg
./scripts/create-ghcr-secret.sh

# Restart deployment
kubectl rollout restart deployment/point-web -n point
```

**Service Not Accessible:**
```bash
# Check service and endpoints
kubectl get svc,endpoints -n point

# Use port forwarding as alternative
kubectl port-forward -n point svc/point-web 3000:3000
```

For more troubleshooting, see `stg/DOCUMENTATION.md`.

## 📚 Documentation

- **[Complete Deployment Guide](stg/DOCUMENTATION.md)** - Comprehensive documentation (1,800+ lines)
  - Quick Start (k3d and k3s)
  - Architecture and components
  - Deployment methods
  - Service access
  - Configuration
  - Monitoring and logging
  - Troubleshooting
  - Production deployment
  - Scripts reference
  - Maintenance procedures

## 🔒 Security

### Production Checklist

- [ ] Change all default passwords
- [ ] Use external secrets management (Sealed Secrets)
- [ ] Enable TLS/SSL with cert-manager
- [ ] Configure network policies
- [ ] Set up RBAC properly
- [ ] Scan container images for vulnerabilities
- [ ] Configure firewall rules
- [ ] Enable audit logging
- [ ] Implement secrets rotation
- [ ] Set up backup strategy

See `stg/DOCUMENTATION.md` for detailed production deployment guide.

