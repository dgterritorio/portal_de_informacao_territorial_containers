#!/bin/bash
# PoInT Platform — Apply Drupal News content-type changes to a running K8s cluster
#
# Usage:
#   ./scripts/setup-drupal-news.sh [NAMESPACE] [POD_LABEL_SELECTOR]
#
# Defaults:
#   NAMESPACE           = point
#   POD_LABEL_SELECTOR  = app=drupal

set -euo pipefail

# ── Configuration ────────────────────────────────────────────────────────────
NAMESPACE="${1:-point}"
SELECTOR="${2:-app=drupal}"

# ── Colours ──────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
ok()   { echo -e "${GREEN}✓ $*${NC}"; }
warn() { echo -e "${YELLOW}⚠  $*${NC}"; }
err()  { echo -e "${RED}✗  $*${NC}"; exit 1; }
info() { echo "   $*"; }

echo ""
echo "=================================================="
echo " PoInT — Drupal News content-type migration"
echo " Namespace : ${NAMESPACE}"
echo " Selector  : ${SELECTOR}"
echo "=================================================="
echo ""

# ── Pre-flight checks ────────────────────────────────────────────────────────
command -v kubectl >/dev/null 2>&1 || err "kubectl not found. Install it and configure your kubeconfig."

kubectl cluster-info --request-timeout=5s >/dev/null 2>&1 || err "Cannot reach cluster. Check your kubeconfig / VPN."
ok "Cluster reachable"

POD=$(kubectl get pods -n "${NAMESPACE}" -l "${SELECTOR}" \
      --field-selector=status.phase=Running \
      -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)

[ -z "${POD}" ] && err "No running Drupal pod found in namespace '${NAMESPACE}' with selector '${SELECTOR}'."
ok "Found pod: ${POD}"
echo ""

# ── Helper: run a drush command inside the pod ───────────────────────────────
drush() {
  kubectl exec -n "${NAMESPACE}" "${POD}" -- drush "$@"
}

# ── 1. Ensure News content type exists ───────────────────────────────────────
echo "── Step 1/6  News content type"
drush php:eval "
  \$storage = \Drupal::entityTypeManager()->getStorage('node_type');
  if (!\$storage->load('news')) {
    \$type = \$storage->create([
      'type'        => 'news',
      'name'        => 'News',
      'description' => 'News articles and announcements',
    ]);
    \$type->save();
    echo \"News content type created\n\";
  } else {
    echo \"News content type already exists\n\";
  }
"
ok "News content type ready"

# Rebuild cache so the new bundle is visible to subsequent drush processes
drush cache:rebuild

# ── 2. field_summary (text_long) ─────────────────────────────────────────────
echo "── Step 2/6  field_summary"
drush php:eval "
  \$fs = \Drupal\field\Entity\FieldStorageConfig::loadByName('node', 'field_summary');
  if (!\$fs) {
    \$fs = \Drupal\field\Entity\FieldStorageConfig::create([
      'field_name'  => 'field_summary',
      'entity_type' => 'node',
      'type'        => 'text_long',
    ]);
    \$fs->save();
    echo \"field_summary storage created\n\";
  }
  \$f = \Drupal\field\Entity\FieldConfig::loadByName('node', 'news', 'field_summary');
  if (!\$f) {
    \Drupal\field\Entity\FieldConfig::create([
      'field_storage' => \$fs,
      'bundle'        => 'news',
      'label'         => 'Summary',
      'required'      => TRUE,
    ])->save();
    echo \"field_summary field created\n\";
  } else {
    echo \"field_summary already exists\n\";
  }
"
ok "field_summary ready"

# ── 3. field_published_date (datetime) ───────────────────────────────────────
echo "── Step 3/6  field_published_date"
drush php:eval "
  \$fs = \Drupal\field\Entity\FieldStorageConfig::loadByName('node', 'field_published_date');
  if (!\$fs) {
    \$fs = \Drupal\field\Entity\FieldStorageConfig::create([
      'field_name'  => 'field_published_date',
      'entity_type' => 'node',
      'type'        => 'datetime',
      'settings'    => ['datetime_type' => 'datetime'],
    ]);
    \$fs->save();
    echo \"field_published_date storage created\n\";
  }
  \$f = \Drupal\field\Entity\FieldConfig::loadByName('node', 'news', 'field_published_date');
  if (!\$f) {
    \Drupal\field\Entity\FieldConfig::create([
      'field_storage' => \$fs,
      'bundle'        => 'news',
      'label'         => 'Published Date',
      'required'      => FALSE,
      'description'   => 'Date when the news was published',
    ])->save();
    echo \"field_published_date field created\n\";
  } else {
    echo \"field_published_date already exists\n\";
  }
"
ok "field_published_date ready"

# ── 4. field_weight on News (reuse existing storage if present) ───────────────
echo "── Step 4/6  field_weight on News"
drush php:eval "
  \$fs = \Drupal\field\Entity\FieldStorageConfig::loadByName('node', 'field_weight');
  if (!\$fs) {
    \$fs = \Drupal\field\Entity\FieldStorageConfig::create([
      'field_name'  => 'field_weight',
      'entity_type' => 'node',
      'type'        => 'integer',
    ]);
    \$fs->save();
    echo \"field_weight storage created\n\";
  }
  \$f = \Drupal\field\Entity\FieldConfig::loadByName('node', 'news', 'field_weight');
  if (!\$f) {
    \Drupal\field\Entity\FieldConfig::create([
      'field_storage' => \$fs,
      'bundle'        => 'news',
      'label'         => 'Weight',
      'required'      => FALSE,
      'default_value' => [['value' => 0]],
      'description'   => 'Order of display (lower numbers appear first)',
    ])->save();
    echo \"field_weight added to News\n\";
  } else {
    echo \"field_weight already exists on News\n\";
  }
"
ok "field_weight ready"

# ── 5. Permissions ───────────────────────────────────────────────────────────
echo "── Step 5/6  Permissions"
drush php:eval "
  \$rs = \Drupal::entityTypeManager()->getStorage('user_role');

  \$anon = \$rs->load('anonymous');
  if (\$anon) {
    \$anon->grantPermission('access content');
    \$anon->save();
    echo \"Anonymous: access content granted\n\";
  }

  \$auth = \$rs->load('authenticated');
  if (\$auth) {
    foreach ([
      'access content',
      'create news content',
      'edit own news content',
      'edit any news content',
      'delete own news content',
      'delete any news content',
    ] as \$perm) {
      \$auth->grantPermission(\$perm);
    }
    \$auth->save();
    echo \"Authenticated: full CRUD on News granted\n\";
  }
"
ok "Permissions configured"

# ── 6. Cache rebuild ─────────────────────────────────────────────────────────
echo "── Step 6/6  Cache rebuild"
drush cache:rebuild
ok "Cache rebuilt"

# ── Done ─────────────────────────────────────────────────────────────────────
echo ""
echo "=================================================="
ok "Drupal News migration complete"
echo ""
info "JSON:API endpoint for News nodes:"
info "  /drupal/jsonapi/node/news"
echo "=================================================="
echo ""
