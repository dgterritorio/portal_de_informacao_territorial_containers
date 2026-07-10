#!/bin/bash

# PoInT Platform - Dump siteindex tables (TST)
# Streams a pg_dump custom-format archive of the pages and page_chunks tables
# from the point-intelligence-db pod to a local file.
#
# Usage: ./dump-siteindex.sh [output_file]
#   output_file  defaults to siteindex_YYYYMMDD_HHMMSS.dump

set -e

NAMESPACE="point"
DB_APP="point-intelligence-db"
DB_USER="indexer"
DB_NAME="siteindex"
OUTPUT="${1:-siteindex_$(date +%Y%m%d_%H%M%S).dump}"

echo "========================================="
echo "PoInT Platform - Dump siteindex"
echo "Environment: TST"
echo "========================================="
echo ""

if ! command -v kubectl &> /dev/null; then
    echo "Error: kubectl is not installed or not in PATH"
    exit 1
fi

# Locate the running DB pod
DB_POD=$(kubectl get pod -n "$NAMESPACE" -l app="$DB_APP" \
    -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
if [ -z "$DB_POD" ]; then
    echo "Error: No running $DB_APP pod found in namespace '$NAMESPACE'"
    exit 1
fi
echo "Found pod : $DB_POD"
echo "Output    : $OUTPUT"
echo ""

# Read password from the cluster secret (never touches the process list on the host)
DB_PASSWORD=$(kubectl get secret point-secrets -n "$NAMESPACE" \
    -o jsonpath='{.data.crawler-postgres-password}' | base64 -d)

echo "Dumping tables: pages, page_chunks ..."
kubectl exec -n "$NAMESPACE" "$DB_POD" -- bash -c \
    "PGPASSWORD='${DB_PASSWORD}' pg_dump \
        --format=custom \
        --no-owner \
        --no-acl \
        --table=pages \
        --table=page_chunks \
        --dbname=postgresql://${DB_USER}:${DB_PASSWORD}@localhost:5432/${DB_NAME}" \
    > "$OUTPUT"

SIZE=$(wc -c < "$OUTPUT" | tr -d ' ')
echo ""
echo "========================================="
echo "Dump complete."
echo "  File : $OUTPUT"
echo "  Size : $SIZE bytes"
echo "========================================="
echo ""

