#!/bin/bash

# PoInT Platform - Restore siteindex tables (TST)
# Copies a pg_dump custom-format archive into the point-intelligence-db pod
# and restores the pages and page_chunks tables from it.
#
# Usage: ./restore-siteindex.sh <dump_file>
#
# WARNING: All existing data in pages and page_chunks will be DELETED before
#          the restore begins.

set -e

NAMESPACE="point"
DB_APP="point-intelligence-db"
DB_USER="indexer"
DB_NAME="siteindex"
REMOTE_PATH="/tmp/restore_siteindex.dump"

echo "========================================="
echo "PoInT Platform - Restore siteindex"
echo "Environment: TST"
echo "========================================="
echo ""

DUMP_FILE="${1:-}"
if [ -z "$DUMP_FILE" ]; then
    echo "Usage: ./restore-siteindex.sh <dump_file>"
    exit 1
fi
if [ ! -f "$DUMP_FILE" ]; then
    echo "Error: Dump file not found: $DUMP_FILE"
    exit 1
fi

echo "WARNING: This will DELETE all existing rows in pages and page_chunks"
echo "and restore from: $DUMP_FILE"
echo ""
read -p "Are you sure you want to continue? (yes/no): " -r
echo ""

if [[ ! $REPLY =~ ^[Yy][Ee][Ss]$ ]]; then
    echo "Restore cancelled."
    exit 0
fi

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
echo ""

# Read password from the cluster secret
DB_PASSWORD=$(kubectl get secret point-secrets -n "$NAMESPACE" \
    -o jsonpath='{.data.crawler-postgres-password}' | base64 -d)

# Copy dump file into the pod
echo "Copying dump file to pod ..."
kubectl cp "$DUMP_FILE" "${NAMESPACE}/${DB_POD}:${REMOTE_PATH}"
echo "✓ File copied"

# Truncate existing data (child table first, then parent; CASCADE handles FK order)
echo "Truncating existing tables ..."
kubectl exec -n "$NAMESPACE" "$DB_POD" -- bash -c \
    "PGPASSWORD='${DB_PASSWORD}' psql \
        --dbname=postgresql://${DB_USER}:${DB_PASSWORD}@localhost:5432/${DB_NAME} \
        -c 'TRUNCATE page_chunks, pages RESTART IDENTITY CASCADE'"
echo "✓ Tables cleared"

# Restore data (schema already exists via init.sql, so --data-only is safe)
echo "Restoring from dump ..."
kubectl exec -n "$NAMESPACE" "$DB_POD" -- bash -c \
    "PGPASSWORD='${DB_PASSWORD}' pg_restore \
        --data-only \
        --no-owner \
        --no-acl \
        --dbname=postgresql://${DB_USER}:${DB_PASSWORD}@localhost:5432/${DB_NAME} \
        ${REMOTE_PATH}"
echo "✓ Restore complete"

# Remove the temporary file from the pod
kubectl exec -n "$NAMESPACE" "$DB_POD" -- rm -f "$REMOTE_PATH"
echo "✓ Temp file removed"

echo ""
echo "========================================="
echo "Restore complete."
echo "  Source : $DUMP_FILE"
echo "========================================="
echo ""

