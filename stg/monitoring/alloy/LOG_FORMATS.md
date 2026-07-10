# Log Format Reference

This document describes the log formats for Keycloak and point-integration-service, and how Grafana Alloy processes them.

## Keycloak Log Format

### Standard Format
```
YYYY-MM-DD HH:MM:SS,mmm LEVEL [thread] (logger) message
```

### Example
```
2024-02-15 10:30:45,123 INFO  [main] (org.keycloak.services) KC-SERVICES0001: Loading config from standalone.xml
2024-02-15 10:30:46,456 WARN  [http-thread-1] (org.keycloak.events) type=LOGIN_ERROR, realmId=master, clientId=security-admin-console
2024-02-15 10:30:47,789 ERROR [http-thread-2] (org.keycloak.authentication) Failed to authenticate user
```

### Regex Pattern
```regex
^(?P<timestamp>\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2},\d{3}) (?P<level>\w+)\s+\[(?P<thread>[^\]]+)\] \((?P<logger>[^)]+)\) (?P<message>.*)
```

### Extracted Fields
- **timestamp**: `2024-02-15 10:30:45,123`
- **level**: `INFO`, `WARN`, `ERROR`, `DEBUG`, `TRACE`
- **thread**: `main`, `http-thread-1`, etc.
- **logger**: `org.keycloak.services`, `org.keycloak.events`, etc.
- **message**: The actual log message

### Labels Added by Alloy
- `level`: Log level (INFO, WARN, ERROR, etc.)
- `logger`: Logger name
- `app`: keycloak
- `pod`: Pod name
- `namespace`: point
- `container`: keycloak
- `node`: Node name

---

## point-integration-service Log Format (Spring Boot)

### Standard Format
```
YYYY-MM-DDTHH:MM:SS.sssZ LEVEL pid --- [thread] logger : message
```

### Example
```
2024-02-15T10:30:45.123Z  INFO 1 --- [main] c.i.p.PointIntegrationServiceApplication : Starting PointIntegrationServiceApplication
2024-02-15T10:30:46.456Z  WARN 1 --- [http-nio-8081-exec-1] c.i.p.controller.AuthController : Authentication failed for user: john.doe
2024-02-15T10:30:47.789Z ERROR 1 --- [http-nio-8081-exec-2] c.i.p.service.DataService : Failed to fetch data from external API
```

### Regex Pattern
```regex
^(?P<timestamp>\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d+Z?)\s+(?P<level>\w+)\s+(?P<pid>\d+)\s+---\s+\[\s*(?P<thread>[^\]]+)\]\s+(?P<logger>\S+)\s*:\s+(?P<message>.*)
```

### Extracted Fields
- **timestamp**: `2024-02-15T10:30:45.123Z`
- **level**: `INFO`, `WARN`, `ERROR`, `DEBUG`, `TRACE`
- **pid**: Process ID (usually `1` in containers)
- **thread**: `main`, `http-nio-8081-exec-1`, etc.
- **logger**: `c.i.p.PointIntegrationServiceApplication`, etc.
- **message**: The actual log message

### Labels Added by Alloy
- `level`: Log level (INFO, WARN, ERROR, etc.)
- `logger`: Logger name
- `app`: point-integration-service
- `pod`: Pod name
- `namespace`: point
- `container`: point-integration-service
- `node`: Node name

---

## JSON Logs (Optional)

If your application outputs JSON logs, Alloy can parse them too. Example:

### JSON Format
```json
{
  "timestamp": "2024-02-15T10:30:45.123Z",
  "level": "INFO",
  "logger": "com.integramind.point.service.DataService",
  "message": "Processing request",
  "thread": "http-nio-8081-exec-1",
  "context": {
    "userId": "12345",
    "requestId": "abc-def-ghi"
  }
}
```

### Alloy JSON Processing
The configuration includes a `stage.json` block that can extract fields from JSON logs:
```
stage.json {
  expressions = {
    level   = "level",
    message = "message",
    logger  = "logger",
  }
}
```

---

## Testing Log Formats

### View Raw Logs

**Keycloak:**
```bash
kubectl logs -n point deployment/keycloak --tail=50
```

**point-integration-service:**
```bash
kubectl logs -n point deployment/point-integration-service --tail=50
```

### Test Regex Patterns

Use online regex testers:
- [regex101.com](https://regex101.com/)
- [regexr.com](https://regexr.com/)

1. Copy the regex pattern from the Alloy config
2. Paste sample log lines
3. Verify all fields are captured correctly

### Verify in Grafana

Query logs with extracted labels:

```logql
# Show all log levels
{app="keycloak"} | json | line_format "{{.level}}: {{.message}}"

# Filter by specific logger
{app="point-integration-service", logger=~".*Controller"}

# Count logs by level
sum by (level) (count_over_time({app=~"keycloak|point-integration-service"}[5m]))
```

---

## Common Issues

### Logs Not Parsed

**Symptom**: Logs appear in Loki but without extracted labels

**Solution**:
1. Check the log format matches the regex
2. View raw logs to verify format
3. Update regex pattern in `configmap.yaml`
4. Restart Alloy: `kubectl rollout restart daemonset/alloy -n point`

### Missing Timestamps

**Symptom**: Logs have incorrect timestamps

**Solution**:
1. Verify timestamp format in logs
2. Update `stage.timestamp` format in config
3. Common formats:
   - `2006-01-02 15:04:05,000` (Keycloak)
   - `RFC3339` (Spring Boot)
   - `2006-01-02T15:04:05.000Z07:00` (Custom)

### Special Characters

**Symptom**: Logs with special characters break parsing

**Solution**:
1. Escape special characters in regex: `\[`, `\]`, `\(`, `\)`, `\.`
2. Use `.*` for message field to capture everything
3. Test with actual log samples

---

## Customization

### Add Custom Fields

To extract additional fields, update the regex and labels:

```
stage.regex {
  expression = "^(?P<timestamp>...) (?P<level>...) (?P<custom_field>...)"
}

stage.labels {
  values = {
    level        = "",
    custom_field = "",
  }
}
```

### Filter Specific Logs

Drop logs matching a pattern:

```
stage.match {
  selector = "{app=\"keycloak\"}"
  
  stage.match {
    pipeline_name = "drop_health_checks"
    selector      = "{} |= \"health\""
    action        = "drop"
  }
}
```

---

## References

- [Grafana Alloy Processing Stages](https://grafana.com/docs/alloy/latest/reference/components/loki.process/)
- [LogQL Documentation](https://grafana.com/docs/loki/latest/logql/)
- [Go Time Format Reference](https://pkg.go.dev/time#pkg-constants)

