#!/bin/bash

# PoInT Platform - Restore siteindex tables (PRD)
# Restores the pages and page_chunks tables from a pg_dump custom-format archive
# into the metal PostgreSQL at 192.168.2.39.
#
# PRD: PostgreSQL runs on metal (192.168.2.39) instead of in the k3s cluster.
# This script runs pg_restore from a temporary k8s pod that can reach the metal host.
#
# Usage: ./restore-siteindex.sh <dump_file>
#
# WARNING: All existing data in pages and page_chunks will be DELETED before
#          the restore begins.

set -e

NAMESPACE="point"
PG_HOST="192.168.2.39"
PG_PORT="5432"
DB_USER="indexer"
DB_NAME="siteindex"

echo "========================================="
echo "PoInT Platform - Restore siteindex"
echo "Environment: PRD"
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
echo "Target: ${PG_HOST}:${PG_PORT}/${DB_NAME}"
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

# Read password from the cluster secret
DB_PASSWORD=$(kubectl get secret point-secrets -n "$NAMESPACE" \
    -o jsonpath='{.data.crawler-postgres-password}' | base64 -d)

# Create a ConfigMap with the dump file so the temporary pod can access it
DUMP_CM="restore-siteindex-dump-$(date +%s)"
echo "Uploading dump file to cluster..."
kubectl create configmap "$DUMP_CM" --from-file=restore.dump="$DUMP_FILE" -n "$NAMESPACE"
echo "✓ Dump file uploaded"

# Truncate existing data (child table first, then parent; CASCADE handles FK order)
echo "Truncating existing tables ..."
kubectl run pg-restore-siteindex --image=pgvector/pgvector:pg16 --restart=Never --rm -i --quiet -- \
    bash -c "PGPASSWORD='${DB_PASSWORD}' psql \
        --dbname=postgresql://${DB_USER}:${DB_PASSWORD}@${PG_HOST}:${PG_PORT}/${DB_NAME} \
        -c 'TRUNCATE page_chunks, pages RESTART IDENTITY CASCADE'" \
    2>/dev/null
echo "✓ Tables cleared"

# Restore data (schema already exists, so --data-only is safe)
echo "Restoring from dump ..."
kubectl run pg-restore-siteindex-2 --image=pgvector/pgvector:pg16 --restart=Never --rm -i --quiet -- \
    bash -c "PGPASSWORD='${DB_PASSWORD}' pg_restore \
        --data-only \
        --no-owner \
        --no-acl \
        --dbname=postgresql://${DB_USER}:${DB_PASSWORD}@${PG_HOST}:${PG_PORT}/${DB_NAME} \
        /dev/stdin" \
    < "$DUMP_FILE"
echo "✓ Restore complete"

# Clean up the ConfigMap
kubectl delete configmap "$DUMP_CM" -n "$NAMESPACE" 2>/dev/null || true
echo "✓ Temp resources cleaned up"

echo ""
echo "========================================="
echo "Restore complete."
echo "  Source : $DUMP_FILE"
echo "  Target : ${PG_HOST}:${PG_PORT}/${DB_NAME}"
echo "========================================="
echo ""

