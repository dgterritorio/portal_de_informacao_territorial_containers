# PoInT Platform — Deployment & Cluster Operations Guide

All services run on **K3s** inside the `point` namespace.  
Each environment has its own directory (`tst/`, `stg/`) with identical structure.

> **Convention:** In every command below, replace `<env>` with `tst` or `stg` as appropriate.

---

## Table of Contents

1. [Checking Cluster & Pod Status](#1-checking-cluster--pod-status)
2. [Applying Configuration Changes](#2-applying-configuration-changes)
3. [Restarting Services](#3-restarting-services)
4. [Viewing Logs](#4-viewing-logs)
5. [Scaling Services](#5-scaling-services)
6. [Deploying Everything from Scratch](#6-deploying-everything-from-scratch)
7. [Stopping & Starting the Platform](#7-stopping--starting-the-platform)
8. [Updating Container Images](#8-updating-container-images)
9. [Accessing a Pod Shell](#9-accessing-a-pod-shell)
10. [Port Forwarding](#10-port-forwarding)
11. [Helper Scripts](#11-helper-scripts)

---

## 1. Checking Cluster & Pod Status

```bash
# Verify the cluster is reachable
kubectl cluster-info

# List all pods in the point namespace
kubectl get pods -n point

# Watch pods in real-time (Ctrl+C to stop)
kubectl get pods -n point -w

# List all resources (pods, services, deployments, etc.)
kubectl get all -n point

# Show services and their endpoints
kubectl get svc,endpoints -n point

# Show persistent volume claims
kubectl get pvc -n point

# Show recent events (useful for debugging)
kubectl get events -n point --sort-by='.lastTimestamp'

# Show only warning events
kubectl get events -n point --field-selector type=Warning

# Resource usage (requires metrics-server)
kubectl top pods -n point
kubectl top nodes
```

---

## 2. Applying Configuration Changes

When you edit a YAML file (ConfigMap, Deployment, Service, etc.), apply it with:

```bash
# Apply a single file
kubectl apply -f <env>/ingress/nginx-configmap.yaml

# Apply all files in a directory
kubectl apply -f <env>/apps/point-web/

# Apply the entire environment via Kustomize
kubectl apply -k <env>/
```

### Common examples

```bash
# Update nginx configuration
kubectl apply -f <env>/ingress/nginx-configmap.yaml

# Update Grafana dashboards
kubectl apply -f <env>/monitoring/grafana/dashboards-configmap.yaml

# Update application configs
kubectl apply -f <env>/base/configmaps/app-configs.yaml

# Update secrets
kubectl apply -f <env>/base/secrets/secrets.yaml

# Update Traefik ingress configuration (applied to kube-system)
kubectl apply -f <env>/ingress/traefik-prepoint.yaml

# Update Keycloak deployment
kubectl apply -f <env>/auth/keycloak/deployment.yaml
```

> **Important:** Applying a ConfigMap or Secret does **not** automatically restart the pods that use it. You must restart the affected deployment (see next section).

---

## 3. Restarting Services

After applying a config change, restart the affected deployment so pods pick up the new configuration:

```bash
# Restart a specific deployment (zero-downtime rolling restart)
kubectl rollout restart deployment/<name> -n point

# Watch the rollout progress
kubectl rollout status deployment/<name> -n point

# Rollback to the previous version if something goes wrong
kubectl rollout undo deployment/<name> -n point
```

### Service names reference

| Deployment name              | What it runs                  |
|------------------------------|-------------------------------|
| `nginx`                      | Nginx reverse proxy           |
| `point-web`                  | Next.js frontend              |
| `point-backoffice`           | Next.js backoffice            |
| `point-integration-service`  | Spring Boot API               |
| `keycloak`                   | Keycloak auth server          |
| `postgres`                   | PostgreSQL database           |
| `redis`                      | Redis cache                   |
| `grafana`                    | Grafana dashboards            |
| `prometheus`                 | Prometheus metrics            |
| `loki`                       | Loki log aggregation          |
| `drupal`                     | Drupal CMS                    |

DaemonSets (run on every node):

| DaemonSet name | What it runs              |
|----------------|---------------------------|
| `alloy`        | Grafana Alloy log scraper |
| `promtail`     | Promtail log collector    |

```bash
# Restart a DaemonSet
kubectl rollout restart daemonset/alloy -n point
```

### Typical workflows

**Changed nginx config:**
```bash
kubectl apply -f <env>/ingress/nginx-configmap.yaml
kubectl rollout restart deployment/nginx -n point
```

**Changed Grafana dashboard:**
```bash
kubectl apply -f <env>/monitoring/grafana/dashboards-configmap.yaml
kubectl rollout restart deployment/grafana -n point
```

**Changed application environment variables:**
```bash
kubectl apply -f <env>/base/configmaps/env-config.yaml
kubectl rollout restart deployment/point-web -n point
kubectl rollout restart deployment/point-backoffice -n point
```

---

## 4. Viewing Logs

```bash
# Tail logs for a deployment
kubectl logs -f deployment/<name> -n point

# Last 100 lines from a specific app label
kubectl logs -l app=point-web -n point --tail=100

# Logs from a specific pod
kubectl logs <pod-name> -n point

# Previous container logs (if the pod crashed and restarted)
kubectl logs <pod-name> -n point --previous

# All containers in a multi-container pod
kubectl logs <pod-name> -n point --all-containers=true
```

---

## 5. Scaling Services

```bash
# Scale a deployment up or down
kubectl scale deployment/<name> --replicas=<count> -n point

# Examples
kubectl scale deployment/point-web --replicas=3 -n point   # scale up
kubectl scale deployment/point-web --replicas=0 -n point   # stop without deleting
```

---

## 6. Deploying Everything from Scratch

Each environment provides helper scripts:

```bash
cd <env>

# Full deployment (infra + apps, in correct order with health checks)
./scripts/deploy-all.sh

# Or deploy in stages
./scripts/deploy-infra.sh    # databases, auth, monitoring
./scripts/deploy-apps.sh     # application services only
```

Alternatively, use Kustomize:

```bash
kubectl apply -k <env>/
```

---

## 7. Stopping & Starting the Platform

```bash
cd <env>

# Stop all services (scales to 0, preserves data)
./scripts/stop.sh
./scripts/stop.sh --force    # skip confirmation

# Start all services back up
./scripts/start.sh
```

---

## 8. Updating Container Images

```bash
# Update to a specific image version
kubectl set image deployment/point-web \
  point-web=ghcr.io/integramindpt/point/point-web:1.0.5 \
  -n point

# Monitor the rollout
kubectl rollout status deployment/point-web -n point

# Rollback if needed
kubectl rollout undo deployment/point-web -n point
```

---

## 9. Accessing a Pod Shell

```bash
# Open a shell inside a running pod
kubectl exec -it deployment/<name> -n point -- /bin/sh

# Examples
kubectl exec -it deployment/postgres -n point -- psql -U postgres
kubectl exec -it deployment/nginx -n point -- nginx -t
kubectl exec -it deployment/redis -n point -- redis-cli ping
```

---

## 10. Port Forwarding

Access a service locally without NodePort or Ingress:

```bash
kubectl port-forward -n point svc/<service> <local-port>:<service-port>

# Examples
kubectl port-forward -n point svc/grafana 3000:3000        # http://localhost:3000
kubectl port-forward -n point svc/keycloak 8080:8080        # http://localhost:8080
kubectl port-forward -n point svc/point-web 3000:3000       # http://localhost:3000
kubectl port-forward -n point svc/loki 3100:3100            # http://localhost:3100
```

---

## 11. Helper Scripts

Each environment (`tst/scripts/`, `stg/scripts/`) includes:

| Script                   | Purpose                                              |
|--------------------------|------------------------------------------------------|
| `deploy-all.sh`          | Full deployment in correct order with health checks  |
| `deploy-infra.sh`        | Deploy infrastructure only (DBs, auth, monitoring)   |
| `deploy-apps.sh`         | Deploy application services only                     |
| `update-configs.sh`      | Apply config changes and restart affected services   |
| `start.sh`               | Start all services (re-apply kustomization)          |
| `stop.sh`                | Stop all services (scale to 0, preserve data)        |
| `cleanup.sh`             | **Delete all resources** including data (destructive)|
| `create-ghcr-secret.sh`  | Create GitHub Container Registry pull secret         |
| `add-ssl-certs.sh`       | Create self-signed TLS certificates (stg only)       |

### update-configs.sh options

```bash
./scripts/update-configs.sh --nginx       # Update nginx config and restart
./scripts/update-configs.sh --apps        # Restart all application services
./scripts/update-configs.sh --monitoring  # Restart monitoring stack
./scripts/update-configs.sh --secrets     # Update secrets
./scripts/update-configs.sh --postgres    # Update PostgreSQL init scripts
./scripts/update-configs.sh --all         # Update everything
```

