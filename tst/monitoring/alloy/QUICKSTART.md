# Grafana Alloy Quick Start Guide

## What is Grafana Alloy?

Grafana Alloy is the next-generation observability data collector that replaces Promtail. It provides advanced log processing, better performance, and native OpenTelemetry support.

## Quick Deploy

### Option 1: Deploy with Kustomize (Recommended)
```bash
kubectl apply -k tst/
```

### Option 2: Deploy Alloy only
```bash
./tst/scripts/deploy-alloy.sh
```

### Option 3: Manual deployment
```bash
kubectl apply -f tst/monitoring/alloy/rbac.yaml
kubectl apply -f tst/monitoring/alloy/configmap.yaml
kubectl apply -f tst/monitoring/alloy/service.yaml
kubectl apply -f tst/monitoring/alloy/daemonset.yaml
```

## Verify Deployment

Run the verification script:
```bash
./tst/scripts/verify-alloy.sh
```

Or manually check:
```bash
# Check pods are running
kubectl get pods -n point -l app=alloy

# View logs
kubectl logs -n point -l app=alloy -f

# Check metrics
kubectl port-forward -n point svc/alloy 12345:12345
curl http://localhost:12345/metrics
```

## Query Logs in Grafana

1. Access Grafana (default: http://localhost:3000/grafana)
2. Go to **Explore** (compass icon)
3. Select **Loki** datasource
4. Use LogQL queries:

### Common Queries

**All Keycloak logs:**
```logql
{app="keycloak"}
```

**All point-integration-service logs:**
```logql
{app="point-integration-service"}
```

**Error logs only:**
```logql
{app=~"keycloak|point-integration-service", level="ERROR"}
```

**Logs from last 5 minutes:**
```logql
{app="keycloak"} |= "" [5m]
```

**Search for specific text:**
```logql
{app="point-integration-service"} |= "authentication"
```

**Filter by logger:**
```logql
{app="point-integration-service", logger=~".*Controller"}
```

## Configuration

### Scraping Configuration
Alloy is configured to scrape logs from:
- **Keycloak** (app=keycloak)
- **point-integration-service** (app=point-integration-service)

### Log Processing
- **Keycloak**: Extracts timestamp, level, thread, logger, message
- **point-integration-service**: Extracts timestamp, level, pid, thread, logger, message
- **Debug logs**: Dropped by default (configurable)

### Modify Configuration

Edit the ConfigMap:
```bash
kubectl edit configmap alloy-config -n point
```

Or edit the file and reapply:
```bash
vim tst/monitoring/alloy/configmap.yaml
kubectl apply -f tst/monitoring/alloy/configmap.yaml
kubectl rollout restart daemonset/alloy -n point
```

## Troubleshooting

### No logs appearing

1. Check Alloy is running:
   ```bash
   kubectl get pods -n point -l app=alloy
   ```

2. Check Alloy logs:
   ```bash
   kubectl logs -n point -l app=alloy
   ```

3. Verify target pods are running:
   ```bash
   kubectl get pods -n point -l app=keycloak
   kubectl get pods -n point -l app=point-integration-service
   ```

4. Check Loki is accessible:
   ```bash
   kubectl get pods -n point -l app=loki
   ```

### Logs not parsed correctly

1. View raw logs:
   ```bash
   kubectl logs -n point deployment/keycloak
   kubectl logs -n point deployment/point-integration-service
   ```

2. Compare with regex patterns in `configmap.yaml`

3. Test regex patterns online before updating

### High resource usage

1. Check resource limits in `daemonset.yaml`
2. Consider filtering more logs (add more drop rules)
3. Reduce retention period in Loki

## Add More Services

To scrape logs from additional services:

1. Edit `tst/monitoring/alloy/configmap.yaml`
2. Update the regex in the relabel rule:
   ```
   regex = "(keycloak|point-integration-service|new-service)"
   ```
3. Add a new processing stage if needed
4. Apply changes:
   ```bash
   kubectl apply -f tst/monitoring/alloy/configmap.yaml
   kubectl rollout restart daemonset/alloy -n point
   ```

## Migration from Promtail

Alloy runs alongside Promtail. To fully migrate:

1. Verify Alloy is working correctly
2. Edit `tst/kustomization.yaml` and remove Promtail resources
3. Apply: `kubectl apply -k tst/`
4. Delete Promtail: `kubectl delete daemonset promtail -n point`

## Resources

- [Grafana Alloy Docs](https://grafana.com/docs/alloy/latest/)
- [Processing Logs Tutorial](https://grafana.com/docs/alloy/latest/tutorials/processing-logs/)
- [LogQL Documentation](https://grafana.com/docs/loki/latest/logql/)
- [River Language](https://grafana.com/docs/alloy/latest/reference/river/)

## Support

For issues or questions:
1. Check logs: `kubectl logs -n point -l app=alloy`
2. Review configuration: `kubectl get configmap alloy-config -n point -o yaml`
3. Verify RBAC: `kubectl get serviceaccount alloy -n point`

