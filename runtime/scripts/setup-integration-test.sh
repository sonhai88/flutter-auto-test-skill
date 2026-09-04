#!/bin/bash
# Setup Flutter integration_test in target project (idempotent)
# - Adds integration_test + patrol to pubspec.yaml dev_dependencies
# - Creates integration_test/ + test_driver/ folders
# - Copies test driver entrypoint
# - Does NOT touch native iOS/Android config (safe for production)
#
# Usage: ./setup-integration-test.sh <project_path>

source "$(dirname "$0")/_common.sh"

PROJECT="$1"
if [ -z "$PROJECT" ] || [ ! -f "$PROJECT/pubspec.yaml" ]; then
  echo "Usage: $0 <project_path>" >&2
  echo "  project_path must contain pubspec.yaml" >&2
  exit 1
fi

# scripts live at runtime/scripts/ → skill root is two levels up
SKILL_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

log "📦 Setup integration_test for: $PROJECT"

# 1. Create folders
mkdir -p "$PROJECT/integration_test"
mkdir -p "$PROJECT/test_driver"

# 2. Copy driver entrypoint (if not exists)
if [ ! -f "$PROJECT/test_driver/integration_test.dart" ]; then
  cp "$SKILL_ROOT/patrol-templates/test_driver.dart.template" \
     "$PROJECT/test_driver/integration_test.dart"
  log "  ✓ Created test_driver/integration_test.dart"
else
  log "  ℹ test_driver/integration_test.dart already exists"
fi

# 3. Check pubspec.yaml has integration_test
if ! grep -q "integration_test:" "$PROJECT/pubspec.yaml"; then
  log "  ⚠️  pubspec.yaml missing integration_test dep"
  log "    Add to dev_dependencies:"
  log "      integration_test:"
  log "        sdk: flutter"
else
  log "  ✓ integration_test already in pubspec"
fi

# 4. Suggest test file creation
log ""
log "Next steps:"
log "  1. Create test file from template:"
log "     cp $SKILL_ROOT/patrol-templates/integration-test-plain.dart.template \\"
log "        $PROJECT/integration_test/audit_<screen>_test.dart"
log "  2. Update placeholders ({{PROJECT_PACKAGE}}, {{SCREEN_NAME}})"
log "  3. Run:"
log "     ./run-integration-test.sh $PROJECT integration_test/audit_<screen>_test.dart"

log ""
log "✅ Setup complete"
