# Grafana Alloy Log Scraping Configuration

This directory contains the Grafana Alloy configuration for scraping logs from Keycloak and point-integration-service.

## Overview

Grafana Alloy is the next-generation observability data collector from Grafana Labs. It replaces Promtail with more powerful log processing capabilities, including:

- Advanced log parsing and transformation
- Multi-stage processing pipelines
- Better performance and resource efficiency
- Native support for OpenTelemetry
- Dynamic service discovery

## Architecture

```
┌─────────────────┐     ┌─────────────────┐
│   Keycloak      │     │ point-integration│
│   (logs)        │     │   -service       │
└────────┬────────┘     └────────┬─────────┘
         │                       │
         │                       │
         └───────────┬───────────┘
                     │
              ┌──────▼──────┐
              │   Alloy     │
              │ (DaemonSet) │
              └──────┬──────┘
                     │
              ┌──────▼──────┐
              │    Loki     │
              └──────┬──────┘
                     │
              ┌──────▼──────┐
              │   Grafana   │
              └─────────────┘
```

## Components

### 1. ConfigMap (`configmap.yaml`)
Contains the Alloy configuration in River format with:
- Kubernetes service discovery for pods
- Relabeling rules to filter keycloak and point-integration-service
- Log processing pipelines for each service
- Loki write configuration

### 2. DaemonSet (`daemonset.yaml`)
Deploys Alloy as a DaemonSet to run on every node:
- Mounts `/var/log` to access pod logs
- Runs with privileged access to read container logs
- Exposes metrics on port 12345

### 3. RBAC (`rbac.yaml`)
Provides necessary permissions for:
- Service discovery (pods, services, endpoints)
- Reading pod metadata
- Accessing metrics endpoints

### 4. Service (`service.yaml`)
Exposes Alloy metrics for Prometheus scraping

## Log Processing

### Keycloak Logs
- **Format**: `YYYY-MM-DD HH:MM:SS,mmm LEVEL [thread] (logger) message`
- **Extracted fields**: timestamp, level, thread, logger, message
- **Labels added**: level, logger

### point-integration-service Logs
- **Format**: Spring Boot standard format
- **Pattern**: `YYYY-MM-DDTHH:MM:SS.sssZ LEVEL pid --- [thread] logger : message`
- **Extracted fields**: timestamp, level, pid, thread, logger, message
- **Labels added**: level, logger

## Deployment

The Alloy components are included in the main kustomization.yaml:

```bash
kubectl apply -k tst/
```

Or deploy monitoring components separately:

```bash
kubectl apply -f tst/monitoring/alloy/
```

## Verification

Check Alloy is running:
```bash
kubectl get pods -n point -l app=alloy
```

View Alloy logs:
```bash
kubectl logs -n point -l app=alloy -f
```

Check Alloy metrics:
```bash
kubectl port-forward -n point svc/alloy 12345:12345
curl http://localhost:12345/metrics
```

## Querying Logs in Grafana

Access logs in Grafana using LogQL queries:

### All logs from Keycloak:
```logql
{app="keycloak"}
```

### All logs from point-integration-service:
```logql
{app="point-integration-service"}
```

### Error logs only:
```logql
{app=~"keycloak|point-integration-service", level="ERROR"}
```

### Logs from specific logger:
```logql
{app="point-integration-service", logger=~".*Controller"}
```

## Configuration Customization

To modify log processing, edit `configmap.yaml`:

1. **Add more services**: Update the regex in the relabel rule
2. **Change log parsing**: Modify the `stage.regex` expressions
3. **Add more labels**: Update `stage.labels` sections
4. **Filter logs**: Add `stage.match` with `action = "drop"`

After changes, apply the configuration:
```bash
kubectl apply -f tst/monitoring/alloy/configmap.yaml
kubectl rollout restart daemonset/alloy -n point
```

## Troubleshooting

### No logs appearing in Loki

1. Check Alloy is running:
   ```bash
   kubectl get pods -n point -l app=alloy
   ```

2. Check Alloy logs for errors:
   ```bash
   kubectl logs -n point -l app=alloy
   ```

3. Verify Loki is accessible:
   ```bash
   kubectl exec -n point -it deployment/alloy -- wget -O- http://loki:3100/ready
   ```

### Logs not being parsed correctly

1. Check the log format matches the regex patterns
2. View raw logs to verify format:
   ```bash
   kubectl logs -n point deployment/keycloak
   kubectl logs -n point deployment/point-integration-service
   ```

3. Test regex patterns using online tools or update the patterns in configmap.yaml

## Migration from Promtail

Alloy runs alongside Promtail. To fully migrate:

1. Verify Alloy is collecting logs correctly
2. Remove Promtail from kustomization.yaml:
   - Remove `monitoring/promtail/configmap.yaml`
   - Remove `monitoring/promtail/daemonset.yaml`
   - Remove `monitoring/promtail/rbac.yaml`
3. Apply changes: `kubectl apply -k tst/`
4. Delete Promtail resources: `kubectl delete daemonset promtail -n point`

## Resources

- [Grafana Alloy Documentation](https://grafana.com/docs/alloy/latest/)
- [Processing Logs Tutorial](https://grafana.com/docs/alloy/latest/tutorials/processing-logs/)
- [River Language Reference](https://grafana.com/docs/alloy/latest/reference/river/)

