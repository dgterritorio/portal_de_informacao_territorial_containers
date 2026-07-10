# PoInT Kubernetes (k3s) Deployment - Complete Guide

**Version:** 1.0  
**Last Updated:** 2026-02-05

This is the comprehensive documentation for deploying the PoInT (Portal de Informação Territorial) platform on Kubernetes using k3s.

---

## Table of Contents

1. [Overview](#overview)
2. [Quick Start](#quick-start)
3. [Architecture](#architecture)
4. [Prerequisites](#prerequisites)
5. [Deployment Methods](#deployment-methods)
6. [Service Access](#service-access)
7. [Configuration](#configuration)
8. [Monitoring & Logging](#monitoring--logging)
9. [Troubleshooting](#troubleshooting)
10. [Production Deployment](#production-deployment)
11. [Scripts Reference](#scripts-reference)
12. [Maintenance](#maintenance)

---

## Overview

The PoInT platform is a complete territorial information portal deployed on Kubernetes (k3s). This deployment includes:

- **Frontend Applications**: Next.js web and backoffice portals
- **Backend API**: Spring Boot integration service
- **Authentication**: Keycloak identity and access management
- **Databases**: PostgreSQL and Redis
- **Monitoring Stack**: Prometheus, Grafana, Loki, Promtail
- **Reverse Proxy**: Nginx with SSL/TLS support

### Key Features

✅ **Production-Ready**: Health checks, resource limits, persistent storage  
✅ **Complete Monitoring**: Metrics, logs, and dashboards  
✅ **Secure**: SSL/TLS, secrets management, RBAC  
✅ **Flexible Access**: NodePort and Nginx reverse proxy  
✅ **Easy Management**: Automated scripts and kustomize support  

---

## Quick Start

### Choose Your Deployment Method

**Option A: k3d (Recommended for Local Development)**
- Runs k3s in Docker containers
- Easy to create/destroy clusters
- Perfect for macOS/Windows development

**Option B: k3s (Production or Linux)**
- Runs directly on the host
- Lower resource overhead
- Better for production deployments

### k3d Quick Start

```bash
# 1. Install prerequisites
brew install docker k3d kubectl  # macOS
# Or see Prerequisites section for other platforms

# 2. Create k3d cluster with port mappings
k3d cluster create point \
  --port "30000:30000@server:0" \
  --port "30001:30001@server:0" \
  --port "30081:30081@server:0" \
  --port "30180:30180@server:0" \
  --port "30002:30002@server:0" \
  --port "30090:30090@server:0" \
  --port "30080:30080@server:0" \
  --port "30443:30443@server:0" \
  --agents 2 \
  --volume /tmp/k3d-point-storage:/var/lib/rancher/k3s/storage@all

# 3. Verify cluster
kubectl cluster-info
kubectl get nodes

# 4. Create SSL certificates
cd stg
./scripts/add-ssl-certs.sh

# 5. Create GHCR authentication secret
./scripts/create-ghcr-secret.sh

# 6. Deploy all services
./scripts/deploy-all.sh

# 7. Monitor deployment
kubectl get pods -n point -w
```

### k3s Quick Start

```bash
# 1. Install k3s
curl -sfL https://get.k3s.io | sh -

# 2. Configure kubectl
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
# Or for non-root:
mkdir -p ~/.kube
sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config
sudo chown $USER:$USER ~/.kube/config

# 3. Verify k3s
kubectl cluster-info

# 4. Deploy (same as k3d steps 4-7 above)
cd stg
./scripts/add-ssl-certs.sh
./scripts/create-ghcr-secret.sh
./scripts/deploy-all.sh
kubectl get pods -n point -w
```

---

## Architecture

### Directory Structure

```
stg/
├── README.md                          # This documentation
├── kustomization.yaml                 # Kustomize configuration
├── namespace.yaml                     # Namespace definition
│
├── base/                              # Base configurations
│   ├── configmaps/
│   │   ├── postgres-init.yaml         # PostgreSQL init scripts
│   │   └── env-config.yaml            # Environment configuration
│   ├── secrets/
│   │   └── secrets.yaml               # Application secrets
│   └── storage/
│       └── persistent-volumes.yaml    # PersistentVolumeClaims
│
├── database/                          # Database services
│   ├── postgres/                      # PostgreSQL 16
│   └── redis/                         # Redis 7
│
├── monitoring/                        # Monitoring stack
│   ├── prometheus/                    # Metrics collection
│   ├── grafana/                       # Dashboards
│   ├── loki/                          # Log aggregation
│   └── promtail/                      # Log collection
│
├── auth/                              # Authentication
│   └── keycloak/                      # Keycloak 23
│
├── apps/                              # Applications
│   ├── point-integration-service/     # Backend API
│   ├── point-web/                     # Frontend
│   ├── point-backoffice/              # Admin portal
│
├── ingress/                           # Ingress/routing
│   ├── nginx-configmap.yaml           # Nginx configuration
│   ├── nginx-deployment.yaml          # Nginx deployment
│   ├── nginx-service.yaml             # Nginx services
│   └── nodeport-services.yaml         # NodePort services
│
└── scripts/                           # Management scripts
    ├── deploy-all.sh                  # Deploy everything
    ├── deploy-infra.sh                # Deploy infrastructure
    ├── deploy-apps.sh                 # Deploy applications
    ├── stop.sh                        # Stop all services
    ├── start.sh                       # Start all services
    └── cleanup.sh                     # Remove all resources
```

### Component Overview

| Component | Version | Purpose | Storage |
|-----------|---------|---------|---------|
| **PostgreSQL** | 16-alpine | Main database | 10Gi PVC |
| **Redis** | 7-alpine | Cache & sessions | 1Gi PVC |
| **Keycloak** | 23.0.7 | Authentication | Uses PostgreSQL |
| **Prometheus** | latest | Metrics collection | 5Gi PVC |
| **Grafana** | latest | Monitoring dashboards | 2Gi PVC |
| **Loki** | latest | Log aggregation | 5Gi PVC |
| **Promtail** | latest | Log collection | No storage |
| **Nginx** | alpine | Reverse proxy | No storage |
| **point-web** | latest | Next.js frontend | No storage |
| **point-backoffice** | latest | Next.js admin | No storage |
| **point-integration-service** | latest | Spring Boot API | No storage |

**Total Storage Required:** ~23Gi

### Network Architecture

```
Internet/Browser
    ↓
Nginx Reverse Proxy (HTTPS :443, HTTP :80)
    ├── / → point-web:3000
    ├── /backoffice → point-backoffice:3001
    ├── /api → point-integration-service:8081
    ├── /auth → keycloak:8080
    ├── /grafana → grafana:3000
    └── /prometheus → prometheus:9090

Internal Services (ClusterIP only)
    ├── postgres:5432
    ├── redis:6379
    ├── loki:3100
```

---

## Prerequisites

### System Requirements

**Minimum (Development):**
- CPU: 4 cores
- Memory: 8GB RAM
- Storage: 20GB available
- Docker Desktop (for k3d) or Linux (for k3s)

**Recommended (Production):**
- CPU: 8+ cores
- Memory: 16GB+ RAM
- Storage: 100GB+ with proper storage class
- High-availability k3s cluster (3+ server nodes)

### Software Requirements

#### For k3d (Local Development)

**macOS:**
```bash
brew install docker k3d kubectl
```

**Linux:**
```bash
# Install Docker
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh

# Install k3d
curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash

# Install kubectl
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
```

**Windows:**
```powershell
choco install docker-desktop k3d kubectl
```

#### For k3s (Production/Linux)

```bash
# Install k3s
curl -sfL https://get.k3s.io | sh -

# Install kubectl (if not included)
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
```

### GitHub Container Registry Authentication

You need a GitHub Personal Access Token (PAT) with `read:packages` scope to pull private images.

**Create a token:**
1. Go to https://github.com/settings/tokens
2. Click "Generate new token (classic)"
3. Name: `k8s-ghcr-pull`
4. Select scope: `read:packages`
5. Generate and copy the token

**Create the secret:**
```bash
cd stg
./scripts/create-ghcr-secret.sh
# Enter your GitHub username and token when prompted
```

---

## Deployment Methods

### Method 1: All-in-One Deployment (Recommended)

Deploy everything in the correct order with health checks:

```bash
cd stg
./scripts/deploy-all.sh
```

This script:
1. Creates namespace
2. Deploys secrets and ConfigMaps
3. Deploys storage (PVCs)
4. Deploys databases (PostgreSQL, Redis)
5. Waits for databases to be ready
6. Deploys authentication (Keycloak)
7. Deploys monitoring stack (Prometheus, Grafana, Loki, Promtail)
8. Deploys applications (point-web, point-backoffice, point-integration-service)
9. Deploys Nginx reverse proxy
10. Shows deployment status

### Method 2: Staged Deployment

Deploy infrastructure first, then applications:

```bash
# Deploy infrastructure (databases, monitoring, auth)
./scripts/deploy-infra.sh

# Wait for all infrastructure pods to be ready
kubectl get pods -n point -w

# Deploy applications
./scripts/deploy-apps.sh
```

### Method 3: Kustomize (GitOps)

Deploy using kustomize for GitOps workflows:

```bash
cd stg
kubectl apply -k .
```

### Method 4: Manual Deployment

Deploy individual components:

```bash
# Namespace
kubectl apply -f namespace.yaml

# Secrets and ConfigMaps
kubectl apply -f base/secrets/
kubectl apply -f base/configmaps/

# Storage
kubectl apply -f base/storage/

# Databases
kubectl apply -f database/postgres/
kubectl apply -f database/redis/

# Wait for databases
kubectl wait --for=condition=ready pod -l app=postgres -n point --timeout=300s
kubectl wait --for=condition=ready pod -l app=redis -n point --timeout=300s

# Authentication
kubectl apply -f auth/keycloak/

# Monitoring
kubectl apply -f monitoring/prometheus/
kubectl apply -f monitoring/grafana/
kubectl apply -f monitoring/loki/
kubectl apply -f monitoring/promtail/

# Applications
kubectl apply -f apps/point-integration-service/
kubectl apply -f apps/point-web/
kubectl apply -f apps/point-backoffice/

# Ingress/Nginx
kubectl apply -f ingress/
```

---

## Service Access

### Via Nginx Reverse Proxy (Recommended)

**Main Entry Point:** https://localhost

| Path | Service | Description | Credentials |
|------|---------|-------------|-------------|
| **/** | Point Web | Frontend application | - |
| **/backoffice** | Point Backoffice | Admin portal | Via Keycloak |
| **/api** | Integration Service | REST API | - |
| **/auth** | Keycloak | Authentication server | admin / admin |
| **/grafana** | Grafana | Monitoring dashboard | admin / admin123 |
| **/prometheus** | Prometheus | Metrics server | - |

**Notes:**
- HTTP (port 80) automatically redirects to HTTPS (port 443)
- Self-signed certificate warning is normal for local development
- Click "Advanced" → "Proceed to localhost" in browser

### Direct Service Access (NodePort)

Individual services are accessible directly via NodePort:

| Service | URL | NodePort | ClusterIP Port | Credentials |
|---------|-----|----------|----------------|-------------|
| **Point Web** | http://localhost:30000 | 30000 | 3000 | - |
| **Point Backoffice** | http://localhost:30001 | 30001 | 3001 | Via Keycloak |
| **Point Integration API** | http://localhost:30081 | 30081 | 8081 | - |
| **Keycloak** | http://localhost:30180 | 30180 | 8080 | admin / admin |
| **Grafana** | http://localhost:30002 | 30002 | 3000 | admin / admin123 |
| **Prometheus** | http://localhost:30090 | 30090 | 9090 | - |
| **Nginx** | http://localhost:30080 | 30080 | 80 | - |
| **Nginx HTTPS** | https://localhost:30443 | 30443 | 443 | - |

**Internal Services (ClusterIP only):**
- PostgreSQL: `postgres.point.svc.cluster.local:5432`
- Redis: `redis.point.svc.cluster.local:6379`
- Loki: `loki.point.svc.cluster.local:3100`

### Port Forwarding (Alternative)

If NodePort is not available, use port forwarding:

```bash
# Forward point-web
kubectl port-forward -n point svc/point-web 3000:3000

# Forward multiple services (in separate terminals)
kubectl port-forward -n point svc/point-backoffice 3001:3001
kubectl port-forward -n point svc/point-integration-service 8081:8081
kubectl port-forward -n point svc/keycloak 8180:8080
kubectl port-forward -n point svc/grafana 3002:3000
```

---

## Configuration

### Secrets Management

The deployment uses Kubernetes secrets for sensitive data:

```bash
# View existing secrets
kubectl get secrets -n point

# Create/update secrets
kubectl create secret generic point-secrets \
  --from-literal=postgres-password=<strong-password> \
  --from-literal=keycloak-admin-password=<strong-password> \
  --from-literal=grafana-admin-password=<strong-password> \
  -n point --dry-run=client -o yaml | kubectl apply -f -
```

**Default Credentials (⚠️ Change in production!):**
- PostgreSQL: `postgres` / `changeme`
- Keycloak: `admin` / `admin`
- Grafana: `admin` / `admin123`

### Environment Configuration

Browser-facing URLs are configured via ConfigMap (`env-config`):

```yaml
# base/configmaps/env-config.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: env-config
  namespace: point
data:
  API_BASE_URL: "http://api.localhost"
  KEYCLOAK_URL: "http://auth.localhost"
  DOMAIN: "localhost"
  PROTOCOL: "http"
```

**Update for different environments:**
```bash
# Edit ConfigMap
kubectl edit configmap env-config -n point

# Restart affected deployments
kubectl rollout restart deployment/point-web -n point
kubectl rollout restart deployment/point-backoffice -n point
```

### Database Initialization

PostgreSQL automatically creates databases on first startup:

1. **Main Database** (`point`): Default database
2. **Keycloak Database** (`keycloak`): For authentication

Init scripts are in `base/configmaps/postgres-init.yaml`.

**Verify databases:**
```bash
kubectl exec -it deployment/postgres -n point -- \
  psql -U postgres -c "\l"
```

### SSL/TLS Certificates

Nginx uses TLS certificates for HTTPS:

**Create self-signed certificates (development):**
```bash
./scripts/add-ssl-certs.sh
```

**Create trusted certificates (optional):**
```bash
# Install mkcert
brew install mkcert
mkcert -install

# Generate certificates
mkcert localhost 127.0.0.1 ::1

# Create secret
kubectl create secret tls nginx-tls \
  --cert=localhost+2.pem \
  --key=localhost+2-key.pem \
  -n point
```

**Update certificates:**
```bash
# Delete old secret
kubectl delete secret nginx-tls -n point

# Create new secret
kubectl create secret tls nginx-tls \
  --cert=/path/to/tls.crt \
  --key=/path/to/tls.key \
  -n point

# Restart Nginx
kubectl rollout restart deployment/nginx -n point
```

### Resource Limits

Each service has defined resource requests and limits:

**Example (point-web):**
```yaml
resources:
  requests:
    memory: "256Mi"
    cpu: "250m"
  limits:
    memory: "1Gi"
    cpu: "1000m"
```

**Adjust resources:**
```bash
# Edit deployment
kubectl edit deployment point-web -n point

# Or scale replicas
kubectl scale deployment point-web --replicas=3 -n point
```

### Persistent Storage

All stateful services use PersistentVolumeClaims:

```bash
# View PVCs
kubectl get pvc -n point

# View PV details
kubectl describe pvc postgres-data -n point
```

**Storage allocation:**
- postgres-data: 10Gi
- redis-data: 1Gi
- prometheus-data: 5Gi
- grafana-data: 2Gi
- loki-data: 5Gi

---

## Monitoring & Logging

### Grafana (Recommended)

**Access:** https://localhost/grafana or http://localhost:30002
**Credentials:** `admin` / `admin123`

**Features:**
- Real-time metrics visualization
- Log aggregation and search (via Loki)
- Pre-configured dashboards
- Alerting and notifications

**Quick Start:**
```bash
# Open Grafana
open http://localhost:30002

# Login: admin / admin123

# Explore logs
# Navigate to: Explore → Loki
# Query: {namespace="point"}
# Filter by app: {namespace="point", app="point-web"}

# Explore metrics
# Navigate to: Explore → Prometheus
# Query: up{namespace="point"}
```

### Prometheus

**Access:** https://localhost/prometheus or http://localhost:30090

**Useful Queries:**
```promql
# Check if services are up
up{job="point-integration-service"}

# Memory usage
process_resident_memory_bytes{job="point-integration-service"}

# JVM metrics (Spring Boot)
jvm_memory_used_bytes{job="point-integration-service"}

# HTTP request rate
rate(http_server_requests_seconds_count[5m])
```

### Loki (Log Aggregation)

Loki collects logs from all pods via Promtail.

**Query logs via Grafana:**
```logql
# All logs from point namespace
{namespace="point"}

# Logs from specific app
{namespace="point", app="point-web"}

# Error logs
{namespace="point"} |= "ERROR"

# Logs from last hour
{namespace="point"} [1h]
```

### Command Line Monitoring

**Quick status check:**
```bash
# All resources
kubectl get all -n point

# Pods with status
kubectl get pods -n point

# Services and endpoints
kubectl get svc,endpoints -n point

# Persistent volumes
kubectl get pvc -n point
```

**View logs:**
```bash
# View logs for a pod
kubectl logs <pod-name> -n point

# Follow logs (tail -f)
kubectl logs -f <pod-name> -n point

# View previous container logs (if crashed)
kubectl logs <pod-name> -n point --previous

# View logs for all pods with a label
kubectl logs -l app=point-web -n point --tail=100

# View logs from all containers in a pod
kubectl logs <pod-name> -n point --all-containers=true
```

**Resource usage:**
```bash
# Node resource usage
kubectl top nodes

# Pod resource usage
kubectl top pods -n point

# Specific pod
kubectl top pod <pod-name> -n point
```

**Events:**
```bash
# View recent events
kubectl get events -n point --sort-by='.lastTimestamp'

# Watch events in real-time
kubectl get events -n point -w

# Filter warning events
kubectl get events -n point --field-selector type=Warning
```

**Health checks:**
```bash
# Wait for all pods to be ready
kubectl wait --for=condition=ready pod --all -n point --timeout=300s

# Check service endpoints
kubectl get endpoints -n point

# Describe a service
kubectl describe svc point-web -n point
```

---

## Troubleshooting

### Common Issues

#### 1. Pods in CrashLoopBackOff

**Symptoms:**
```bash
kubectl get pods -n point
# pod-name   0/1   CrashLoopBackOff
```

**Diagnosis:**
```bash
# Check pod details
kubectl describe pod <pod-name> -n point

# Check logs
kubectl logs <pod-name> -n point

# Check previous logs if crashed
kubectl logs <pod-name> -n point --previous
```

**Common causes:**
- Database not ready (PostgreSQL/Redis)
- Missing ConfigMap or Secret
- Image pull errors
- Resource limits too low

**Solution:**
```bash
# Wait for dependencies
kubectl wait --for=condition=ready pod -l app=postgres -n point --timeout=300s

# Check init containers (if any)
kubectl logs <pod-name> -n point -c <init-container-name>

# Restart deployment
kubectl rollout restart deployment/<deployment-name> -n point
```

#### 2. Database Connection Errors

**Symptoms:**
- Application logs show "Connection refused" or "Unknown host"
- Services can't connect to PostgreSQL or Redis

**Diagnosis:**
```bash
# Check if PostgreSQL is running
kubectl get pods -n point -l app=postgres

# Check PostgreSQL logs
kubectl logs -n point -l app=postgres --tail=50

# Check service endpoints
kubectl get endpoints -n point postgres
```

**Solution:**
```bash
# Test connection from another pod
kubectl run -it --rm debug --image=postgres:16-alpine -n point -- \
  psql -h postgres -U postgres -d point

# Restart PostgreSQL if needed
kubectl rollout restart deployment/postgres -n point

# Wait for it to be ready
kubectl wait --for=condition=ready pod -l app=postgres -n point --timeout=300s
```

#### 3. Image Pull Errors

**Symptoms:**
```bash
kubectl describe pod <pod-name> -n point
# Events: Failed to pull image ... ImagePullBackOff
```

**Common causes:**
- Missing GHCR authentication secret
- Invalid GitHub token
- Image doesn't exist

**Solution:**
```bash
# Check if secret exists
kubectl get secret ghcr-secret -n point

# Recreate secret
./scripts/create-ghcr-secret.sh

# Verify deployment uses the secret
kubectl get deployment point-web -n point -o yaml | grep -A 2 imagePullSecrets

# Restart deployment
kubectl rollout restart deployment/point-web -n point
```

#### 4. Service Not Accessible

**Symptoms:**
- Cannot access service at http://localhost:30000
- 502 Bad Gateway from Nginx

**Diagnosis:**
```bash
# Check service exists
kubectl get svc -n point

# Check endpoints
kubectl get endpoints -n point

# Check pod status
kubectl get pods -n point
```

**Solution:**
```bash
# For k3d - verify port mappings
k3d cluster list

# Use port forwarding as alternative
kubectl port-forward -n point svc/point-web 3000:3000

# Check Nginx logs
kubectl logs -n point -l app=nginx

# Restart Nginx
kubectl rollout restart deployment/nginx -n point
```

#### 5. Pods Stuck in Pending

**Symptoms:**
```bash
kubectl get pods -n point
# pod-name   0/1   Pending
```

**Diagnosis:**
```bash
kubectl describe pod <pod-name> -n point
```

**Common causes:**

**A. Insufficient resources:**
```bash
# Check node resources
kubectl top nodes
kubectl describe nodes
```

**Solution:** Increase Docker Desktop resources or reduce pod resource requests.

**B. PVC not bound:**
```bash
kubectl get pvc -n point
```

**Solution:**
```bash
# Check storage class
kubectl get storageclass

# For k3d, ensure local-path provisioner is running
kubectl get pods -n kube-system -l app=local-path-provisioner
```

#### 6. Out of Memory / OOMKilled

**Symptoms:**
```bash
kubectl get pods -n point
# pod-name   0/1   OOMKilled
```

**Solution:**

**A. Increase Docker resources:**
- Docker Desktop → Settings → Resources
- Increase Memory to 8-12 GB

**B. Reduce pod resource limits:**
```bash
# Edit deployment
kubectl edit deployment <deployment-name> -n point

# Reduce memory limits in spec.template.spec.containers[].resources.limits
```

#### 7. ConfigMap or Secret Not Found

**Symptoms:**
```bash
# Pod events show: Error: configmap "env-config" not found
```

**Solution:**
```bash
# Apply ConfigMap
kubectl apply -f base/configmaps/env-config.yaml

# Verify it exists
kubectl get configmap env-config -n point

# Restart affected pods
kubectl rollout restart deployment/point-web -n point
```

#### 8. Loki/Promtail Not Collecting Logs

**Symptoms:**
- No logs in Grafana
- Loki datasource shows no data

**Diagnosis:**
```bash
# Check Promtail is running
kubectl get pods -n point -l app=promtail

# Check Promtail logs
kubectl logs -n point -l app=promtail --tail=50

# Check Loki is running
kubectl get pods -n point -l app=loki

# Test Loki API
kubectl port-forward -n point svc/loki 3100:3100
curl http://localhost:3100/ready
```

**Solution:**
```bash
# Restart Promtail
kubectl rollout restart daemonset/promtail -n point

# Restart Loki
kubectl rollout restart deployment/loki -n point
```

### Diagnostic Commands

**Quick health check:**
```bash
# All pods should be Running with READY 1/1
kubectl get pods -n point

# All services should have endpoints
kubectl get endpoints -n point

# Check for warning events
kubectl get events -n point --field-selector type=Warning
```

**Detailed pod inspection:**
```bash
# Full pod details
kubectl describe pod <pod-name> -n point

# Pod YAML
kubectl get pod <pod-name> -n point -o yaml

# Pod logs
kubectl logs <pod-name> -n point --tail=100

# Previous logs (if crashed)
kubectl logs <pod-name> -n point --previous
```

**Network debugging:**
```bash
# Test DNS resolution
kubectl run -it --rm debug --image=busybox -n point -- nslookup postgres

# Test service connectivity
kubectl run -it --rm debug --image=busybox -n point -- wget -O- http://postgres:5432

# Check service endpoints
kubectl get endpoints -n point
```

### Complete Reset

If all else fails, clean up and redeploy:

```bash
# Stop all services
cd stg
./scripts/stop.sh --force

# Or delete everything
./scripts/cleanup.sh

# For k3d, recreate cluster
k3d cluster delete point
# Then follow Quick Start to recreate

# Redeploy
./scripts/deploy-all.sh
```

---

## Production Deployment

### Pre-Production Checklist

#### Security
- [ ] Change all default passwords
- [ ] Use external secrets management (Sealed Secrets, External Secrets Operator)
- [ ] Enable TLS/SSL for all services
- [ ] Configure network policies
- [ ] Set up RBAC properly
- [ ] Enable pod security policies
- [ ] Scan container images for vulnerabilities
- [ ] Configure firewall rules

#### Storage
- [ ] Use production-grade storage class (not local-path)
- [ ] Configure backup strategy for persistent volumes
- [ ] Set up volume snapshots
- [ ] Plan for disaster recovery
- [ ] Configure storage quotas

#### High Availability
- [ ] Run multiple k3s server nodes
- [ ] Configure database replication (PostgreSQL)
- [ ] Set up Redis in cluster mode or with sentinel
- [ ] Configure pod anti-affinity rules
- [ ] Set up load balancer for ingress

#### Monitoring & Logging
- [ ] Configure Prometheus alerts
- [ ] Set up Grafana dashboards
- [ ] Configure log retention policies
- [ ] Set up external log aggregation
- [ ] Configure uptime monitoring
- [ ] Set up APM (Application Performance Monitoring)

#### Resource Management
- [ ] Set appropriate resource requests and limits
- [ ] Configure horizontal pod autoscaling
- [ ] Set up cluster autoscaling
- [ ] Configure pod disruption budgets
- [ ] Plan capacity based on expected load

#### Networking
- [ ] Configure proper DNS
- [ ] Set up SSL certificates (cert-manager)
- [ ] Configure ingress with proper domain names
- [ ] Set up CDN for static assets
- [ ] Configure rate limiting

### Production Configuration Examples

#### 1. Sealed Secrets

Instead of storing secrets in YAML files:

```bash
# Install Sealed Secrets controller
kubectl apply -f https://github.com/bitnami-labs/sealed-secrets/releases/download/v0.24.0/controller.yaml

# Create a sealed secret
kubectl create secret generic point-secrets \
  --from-literal=postgres-password=<strong-password> \
  --from-literal=keycloak-admin-password=<strong-password> \
  --from-literal=grafana-admin-password=<strong-password> \
  --dry-run=client -o yaml | \
  kubeseal -o yaml > base/secrets/sealed-secrets.yaml

# Apply sealed secret
kubectl apply -f base/secrets/sealed-secrets.yaml
```

#### 2. SSL/TLS with cert-manager

```bash
# Install cert-manager
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.13.0/cert-manager.yaml

# Create ClusterIssuer for Let's Encrypt
cat <<EOF | kubectl apply -f -
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-prod
spec:
  acme:
    server: https://acme-v02.api.letsencrypt.org/directory
    email: admin@yourdomain.com
    privateKeySecretRef:
      name: letsencrypt-prod
    solvers:
    - http01:
        ingress:
          class: nginx
EOF
```

#### 3. Horizontal Pod Autoscaling

```yaml
# apps/point-web/hpa.yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: point-web
  namespace: point
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: point-web
  minReplicas: 2
  maxReplicas: 10
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
  - type: Resource
    resource:
      name: memory
      target:
        type: Utilization
        averageUtilization: 80
```

#### 4. Pod Disruption Budget

```yaml
# apps/point-web/pdb.yaml
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: point-web
  namespace: point
spec:
  minAvailable: 1
  selector:
    matchLabels:
      app: point-web
```

#### 5. Network Policies

```yaml
# base/network-policy.yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: point-network-policy
  namespace: point
spec:
  podSelector: {}
  policyTypes:
  - Ingress
  - Egress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          name: point
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          name: point
  - to:
    - namespaceSelector: {}
    ports:
    - protocol: TCP
      port: 53
    - protocol: UDP
      port: 53
```

### Database High Availability

#### PostgreSQL HA Options

**Option 1: CloudNativePG Operator**
```bash
# Install CloudNativePG operator
kubectl apply -f https://raw.githubusercontent.com/cloudnative-pg/cloudnative-pg/release-1.21/releases/cnpg-1.21.0.yaml
```

**Option 2: Managed PostgreSQL**
- AWS RDS
- Google Cloud SQL
- Azure Database for PostgreSQL

**Option 3: Patroni**
- PostgreSQL HA cluster with automatic failover

#### Redis HA Options

- **Redis Sentinel**: For high availability
- **Redis Cluster**: For horizontal scaling
- **Managed Redis**: AWS ElastiCache, Google Memorystore, Azure Cache

### Backup Strategy

#### PostgreSQL Backups

```bash
# Create a CronJob for PostgreSQL backups
cat <<EOF | kubectl apply -f -
apiVersion: batch/v1
kind: CronJob
metadata:
  name: postgres-backup
  namespace: point
spec:
  schedule: "0 2 * * *"  # Daily at 2 AM
  jobTemplate:
    spec:
      template:
        spec:
          containers:
          - name: backup
            image: postgres:16-alpine
            env:
            - name: PGPASSWORD
              valueFrom:
                secretKeyRef:
                  name: point-secrets
                  key: postgres-password
            command:
            - /bin/sh
            - -c
            - |
              pg_dump -h postgres -U postgres point > /backup/point-\$(date +%Y%m%d-%H%M%S).sql
              # Upload to S3 or other storage
            volumeMounts:
            - name: backup
              mountPath: /backup
          restartPolicy: OnFailure
          volumes:
          - name: backup
            persistentVolumeClaim:
              claimName: backup-storage
EOF
```

### Prometheus Alerts

```yaml
# monitoring/prometheus/production-alerts.yaml
groups:
  - name: point_production_alerts
    interval: 30s
    rules:
      - alert: HighErrorRate
        expr: rate(http_requests_total{status=~"5.."}[5m]) > 0.05
        for: 5m
        labels:
          severity: critical
        annotations:
          summary: "High error rate detected"
          description: "Error rate is {{ $value }} for {{ $labels.service }}"

      - alert: HighMemoryUsage
        expr: container_memory_usage_bytes / container_spec_memory_limit_bytes > 0.9
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "High memory usage"
          description: "Memory usage is {{ $value }} for {{ $labels.pod }}"

      - alert: PodCrashLooping
        expr: rate(kube_pod_container_status_restarts_total[15m]) > 0
        for: 5m
        labels:
          severity: critical
        annotations:
          summary: "Pod is crash looping"
          description: "Pod {{ $labels.pod }} is restarting frequently"
```

### Deployment Best Practices

1. **Use GitOps**: Deploy using ArgoCD or Flux
2. **Version Control**: Tag all container images with versions
3. **Rolling Updates**: Configure proper rolling update strategy
4. **Health Checks**: Ensure all services have proper liveness/readiness probes
5. **Resource Quotas**: Set namespace resource quotas
6. **Pod Security**: Use Pod Security Standards
7. **Image Scanning**: Scan images before deployment
8. **Secrets Rotation**: Implement regular secret rotation
9. **Audit Logging**: Enable Kubernetes audit logging
10. **Disaster Recovery**: Test backup and restore procedures regularly

---

## Scripts Reference

### deploy-all.sh

Deploy all services in the correct order with health checks.

```bash
./scripts/deploy-all.sh
```

**What it does:**
1. Creates namespace
2. Deploys secrets and ConfigMaps
3. Deploys storage (PVCs)
4. Deploys databases (PostgreSQL, Redis)
5. Waits for databases to be ready
6. Deploys authentication (Keycloak)
7. Deploys monitoring stack
8. Deploys applications
9. Deploys Nginx reverse proxy
10. Shows deployment status

### deploy-infra.sh

Deploy infrastructure only (databases, monitoring, auth).

```bash
./scripts/deploy-infra.sh
```

**Use case:** When you want to deploy infrastructure first, then applications separately.

### deploy-apps.sh

Deploy applications only (point-web, point-backoffice, point-integration-service).

```bash
./scripts/deploy-apps.sh
```

**Use case:** When infrastructure is already running and you only want to deploy/update applications.

### stop.sh

Stop all services by scaling deployments to 0 replicas.

```bash
# With confirmation prompt
./scripts/stop.sh

# Without confirmation (force)
./scripts/stop.sh --force
./scripts/stop.sh -f
```

**What it does:**
- Scales all deployments to 0 replicas
- Removes Promtail DaemonSet
- Preserves all data and configurations
- Non-destructive (can be restarted with start.sh)

### start.sh

Restart all services by reapplying kustomization.

```bash
./scripts/start.sh
```

**What it does:**
- Reapplies the kustomization
- Brings all deployments back to their configured replica counts
- Shows pod status after starting

### cleanup.sh

Remove all resources from the cluster.

```bash
./scripts/cleanup.sh
```

**⚠️ Warning:** This deletes all data including persistent volumes!

**What it does:**
- Deletes all deployments, services, ConfigMaps, secrets
- Deletes persistent volume claims (data loss!)
- Deletes the namespace

### create-ssl-certs.sh

Create self-signed SSL certificates for Nginx.

```bash
./scripts/add-ssl-certs.sh
```

**What it does:**
- Generates self-signed SSL certificate and key
- Creates Kubernetes secret `nginx-tls`
- Certificates valid for 365 days

### create-ghcr-secret.sh

Create GitHub Container Registry authentication secret.

```bash
./scripts/create-ghcr-secret.sh
```

**What it does:**
- Prompts for GitHub username and token
- Creates Kubernetes secret `ghcr-secret`
- Allows pulling private images from ghcr.io

---

## Maintenance

### Regular Tasks

**Daily:**
- Check monitoring dashboards (Grafana)
- Review alerts in Prometheus
- Check pod status: `kubectl get pods -n point`

**Weekly:**
- Review logs for errors: `kubectl logs -l app=point-web -n point --tail=1000 | grep ERROR`
- Check resource usage: `kubectl top pods -n point`
- Review events: `kubectl get events -n point --field-selector type=Warning`

**Monthly:**
- Update container images to latest versions
- Review and update resource allocations
- Check persistent volume usage
- Rotate secrets and passwords

**Quarterly:**
- Review and update Kubernetes version
- Review security policies
- Update monitoring dashboards
- Capacity planning review

**Annually:**
- Disaster recovery drill
- Security audit
- Performance review

### Update Strategy

#### Update Application Images

```bash
# Update to a new image version
kubectl set image deployment/point-web \
  point-web=ghcr.io/integramindpt/point/point-web:v2.0.0 \
  -n point

# Monitor rollout
kubectl rollout status deployment/point-web -n point

# Rollback if needed
kubectl rollout undo deployment/point-web -n point
```

#### Update Configuration

```bash
# Edit ConfigMap
kubectl edit configmap env-config -n point

# Restart affected deployments
kubectl rollout restart deployment/point-web -n point
kubectl rollout restart deployment/point-backoffice -n point
```

#### Update Secrets

```bash
# Delete old secret
kubectl delete secret point-secrets -n point

# Create new secret
kubectl create secret generic point-secrets \
  --from-literal=postgres-password=<new-password> \
  --from-literal=keycloak-admin-password=<new-password> \
  --from-literal=grafana-admin-password=<new-password> \
  -n point

# Restart affected deployments
kubectl rollout restart deployment/postgres -n point
kubectl rollout restart deployment/keycloak -n point
kubectl rollout restart deployment/grafana -n point
```

### Scaling

#### Manual Scaling

```bash
# Scale point-web to 3 replicas
kubectl scale deployment point-web --replicas=3 -n point

# Scale point-integration-service to 2 replicas
kubectl scale deployment point-integration-service --replicas=2 -n point

# Scale down to 0 (stop without deleting)
kubectl scale deployment point-web --replicas=0 -n point
```

#### Horizontal Pod Autoscaling

```yaml
# Create HPA
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: point-web
  namespace: point
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: point-web
  minReplicas: 2
  maxReplicas: 10
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
```

### Backup and Restore

#### Backup PostgreSQL

```bash
# Manual backup
kubectl exec -it deployment/postgres -n point -- \
  pg_dump -U postgres point > point-backup-$(date +%Y%m%d).sql

# Backup all databases
kubectl exec -it deployment/postgres -n point -- \
  pg_dumpall -U postgres > point-all-backup-$(date +%Y%m%d).sql
```

#### Restore PostgreSQL

```bash
# Restore from backup
cat point-backup-20260205.sql | \
  kubectl exec -i deployment/postgres -n point -- \
  psql -U postgres point
```

#### Backup Persistent Volumes

```bash
# Create volume snapshot (requires snapshot controller)
kubectl create -f - <<EOF
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshot
metadata:
  name: postgres-snapshot
  namespace: point
spec:
  volumeSnapshotClassName: csi-snapclass
  source:
    persistentVolumeClaimName: postgres-data
EOF
```

### Monitoring Cluster Health

```bash
# Quick health check script
cat > health-check.sh <<'EOF'
#!/bin/bash
echo "=== Cluster Health Check ==="
echo ""
echo "Nodes:"
kubectl get nodes
echo ""
echo "Pods:"
kubectl get pods -n point
echo ""
echo "Services:"
kubectl get svc -n point
echo ""
echo "PVCs:"
kubectl get pvc -n point
echo ""
echo "Recent Warning Events:"
kubectl get events -n point --field-selector type=Warning --sort-by='.lastTimestamp' | tail -10
echo ""
echo "Resource Usage:"
kubectl top nodes
kubectl top pods -n point
EOF

chmod +x health-check.sh
./health-check.sh
```

### Cost Optimization

1. **Right-size resources**: Monitor actual usage and adjust requests/limits
2. **Use spot instances**: For non-critical workloads (if on cloud)
3. **Implement autoscaling**: Scale down during low traffic
4. **Optimize storage**: Use appropriate storage classes
5. **Cache effectively**: Leverage Redis for caching
6. **CDN**: Use CDN for static assets

### Cluster Management (k3d)

```bash
# Stop cluster (preserves data)
k3d cluster stop point

# Start cluster again
k3d cluster start point

# Delete cluster (removes all data)
k3d cluster delete point

# List clusters
k3d cluster list

# Get cluster details
k3d cluster get point
```

### Cluster Management (k3s)

```bash
# Check k3s status
sudo systemctl status k3s

# Restart k3s
sudo systemctl restart k3s

# Stop k3s
sudo systemctl stop k3s

# Start k3s
sudo systemctl start k3s

# View k3s logs
sudo journalctl -u k3s -f
```

---

## Additional Resources

### Documentation
- **Kubernetes Documentation**: https://kubernetes.io/docs/
- **k3s Documentation**: https://k3s.io/
- **k3d Documentation**: https://k3d.io/
- **kubectl Cheat Sheet**: https://kubernetes.io/docs/reference/kubectl/cheatsheet/

### Tools
- **Lens**: https://k8slens.dev/ - Kubernetes IDE
- **k9s**: https://k9scli.io/ - Terminal UI for Kubernetes
- **Stern**: https://github.com/stern/stern - Multi-pod log tailing
- **Octant**: https://octant.dev/ - Web-based Kubernetes UI

### Monitoring
- **Prometheus**: https://prometheus.io/docs/
- **Grafana**: https://grafana.com/docs/
- **Loki**: https://grafana.com/docs/loki/

### Security
- **Sealed Secrets**: https://github.com/bitnami-labs/sealed-secrets
- **cert-manager**: https://cert-manager.io/
- **Kubernetes Security Best Practices**: https://kubernetes.io/docs/concepts/security/

---

## Support and Troubleshooting

### Getting Help

1. **Check logs:**
   ```bash
   kubectl logs -n point <pod-name> --tail=100
   ```

2. **Check events:**
   ```bash
   kubectl get events -n point --sort-by='.lastTimestamp'
   ```

3. **Describe resource:**
   ```bash
   kubectl describe pod <pod-name> -n point
   ```

4. **Check this documentation** for common issues and solutions

### Common Commands Quick Reference

```bash
# View all resources
kubectl get all -n point

# View pods
kubectl get pods -n point

# View services
kubectl get svc -n point

# View logs
kubectl logs -f <pod-name> -n point

# Describe pod
kubectl describe pod <pod-name> -n point

# Execute command in pod
kubectl exec -it <pod-name> -n point -- /bin/sh

# Port forward
kubectl port-forward -n point svc/<service-name> <local-port>:<service-port>

# Restart deployment
kubectl rollout restart deployment/<deployment-name> -n point

# Scale deployment
kubectl scale deployment/<deployment-name> --replicas=<count> -n point

# View resource usage
kubectl top pods -n point
kubectl top nodes
```

---

## Changelog

### Version 1.0 (2026-02-05)
- Initial comprehensive documentation
- Merged all separate documentation files
- Updated all ports, URLs, and configurations
- Added complete troubleshooting guide
- Added production deployment guide
- Added scripts reference
- Added maintenance procedures

---

**End of Documentation**

For questions or issues, please refer to the troubleshooting section or check the Kubernetes/k3s documentation.

