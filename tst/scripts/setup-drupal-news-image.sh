#!/bin/bash
# PoInT Platform — Add field_image to the Drupal 'news' content type on a running K8s cluster
#
# Usage:
#   ./scripts/setup-drupal-news-image.sh [NAMESPACE] [POD_LABEL_SELECTOR]
#
# Defaults:
#   NAMESPACE           = point
#   POD_LABEL_SELECTOR  = app=drupal

set -euo pipefail

# ── Configuration ────────────────────────────────────────────────────────────
NAMESPACE="${1:-point}"
SELECTOR="${2:-app=drupal}"

# ── Colours ──────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
ok()   { echo -e "${GREEN}✓ $*${NC}"; }
warn() { echo -e "${YELLOW}⚠  $*${NC}"; }
err()  { echo -e "${RED}✗  $*${NC}"; exit 1; }
step() { echo -e "${CYAN}$*${NC}"; }

echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║       PoInT Drupal News Image Field Setup Script          ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo " Namespace : ${NAMESPACE}"
echo " Selector  : ${SELECTOR}"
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

# ── Step 1: Enable Image module ───────────────────────────────────────────────
step "── Step 1/4  Enable Drupal Image module"
drush -y pm:enable image > /dev/null 2>&1
ok "Image module enabled (or was already enabled)"

# ── Step 2: Create field_image on 'news' content type ────────────────────────
step "── Step 2/4  Create field_image on 'news' content type"
drush php:eval "
  \$field_storage = \Drupal\field\Entity\FieldStorageConfig::loadByName('node', 'field_image');
  if (!\$field_storage) {
    \$field_storage = \Drupal\field\Entity\FieldStorageConfig::create([
      'field_name'  => 'field_image',
      'entity_type' => 'node',
      'type'        => 'image',
      'cardinality' => 1,
      'settings'    => [
        'uri_scheme'    => 'public',
        'default_image' => ['uuid' => '', 'alt' => '', 'title' => '', 'width' => NULL, 'height' => NULL],
      ],
    ]);
    \$field_storage->save();
    echo \"field_image storage created\n\";
  } else {
    echo \"field_image storage already exists\n\";
  }

  \$field = \Drupal\field\Entity\FieldConfig::loadByName('node', 'news', 'field_image');
  if (!\$field) {
    \Drupal\field\Entity\FieldConfig::create([
      'field_storage' => \$field_storage,
      'bundle'        => 'news',
      'label'         => 'Image',
      'required'      => FALSE,
      'settings'      => [
        'file_extensions'    => 'png gif jpg jpeg webp',
        'max_filesize'       => '5 MB',
        'alt_field'          => TRUE,
        'alt_field_required' => FALSE,
        'title_field'        => FALSE,
        'title_field_required' => FALSE,
        'default_image'      => ['uuid' => '', 'alt' => '', 'title' => '', 'width' => NULL, 'height' => NULL],
      ],
    ])->save();
    echo \"field_image field created on news\n\";
  } else {
    echo \"field_image field already exists on news\n\";
  }
"
ok "field_image field configured"



# ── Step 3: Grant file upload permissions ────────────────────────────────────
step "── Step 3/4  Grant file upload permissions"
drush php:eval "
  \$role_storage = \Drupal::entityTypeManager()->getStorage('user_role');
  foreach (['authenticated', 'administrator'] as \$rid) {
    \$role = \$role_storage->load(\$rid);
    if (\$role && !\$role->hasPermission('create files')) {
      \$role->grantPermission('create files');
      \$role->save();
      echo \"Permission 'create files' granted to \$rid\n\";
    } else {
      echo \"Permission 'create files' already set for \$rid\n\";
    }
  }
"
ok "File upload permissions configured"

# ── Step 4: Rebuild cache ─────────────────────────────────────────────────────
step "── Step 4/4  Rebuild Drupal cache"
drush cache:rebuild > /dev/null
ok "Cache rebuilt"

# ── Done ─────────────────────────────────────────────────────────────────────
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                    ✨ Setup Complete! ✨                   ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "  The 'field_image' image field has been added to the"
echo "  Drupal 'news' content type."
echo ""
echo "  Supported formats : PNG, GIF, JPG, JPEG, WebP"
echo "  Max file size     : 5 MB"
echo ""
echo "  Images can now be uploaded from the backoffice CMS page"
echo "  via:  POST /api/drupal/admin/news/{id}/image"
echo ""
ok "Done! 🎉"
echo ""
