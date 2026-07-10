#!/bin/bash

# PoInT Platform - Dump siteindex tables (PRD)
# Streams a pg_dump custom-format archive of the pages and page_chunks tables
# from the metal PostgreSQL at 192.168.2.39 to a local file.
#
# PRD: PostgreSQL runs on metal (192.168.2.39) instead of in the k3s cluster.
# This script runs pg_dump from a temporary k8s pod that can reach the metal host.
#
# Usage: ./dump-siteindex.sh [output_file]
#   output_file  defaults to siteindex_YYYYMMDD_HHMMSS.dump

set -e

NAMESPACE="point"
PG_HOST="192.168.2.39"
PG_PORT="5432"
DB_USER="indexer"
DB_NAME="siteindex"
OUTPUT="${1:-siteindex_$(date +%Y%m%d_%H%M%S).dump}"

echo "========================================="
echo "PoInT Platform - Dump siteindex"
echo "Environment: PRD"
echo "========================================="
echo ""

if ! command -v kubectl &> /dev/null; then
    echo "Error: kubectl is not installed or not in PATH"
    exit 1
fi

echo "Host     : $PG_HOST:$PG_PORT"
echo "Output   : $OUTPUT"
echo ""

# Read password from the cluster secret (never touches the process list on the host)
DB_PASSWORD=$(kubectl get secret point-secrets -n "$NAMESPACE" \
    -o jsonpath='{.data.crawler-postgres-password}' | base64 -d)

echo "Dumping tables: pages, page_chunks ..."
kubectl run pg-dump-siteindex --image=pgvector/pgvector:pg16 --restart=Never --rm -i --quiet -- \
    bash -c "PGPASSWORD='${DB_PASSWORD}' pg_dump \
        --format=custom \
        --no-owner \
        --no-acl \
        --table=pages \
        --table=page_chunks \
        --dbname=postgresql://${DB_USER}:${DB_PASSWORD}@${PG_HOST}:${PG_PORT}/${DB_NAME}" \
    > "$OUTPUT"

SIZE=$(wc -c < "$OUTPUT" | tr -d ' ')
echo ""
echo "========================================="
echo "Dump complete."
echo "  File : $OUTPUT"
echo "  Size : $SIZE bytes"
echo "========================================="
echo ""

