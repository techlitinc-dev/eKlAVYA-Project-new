#!/usr/bin/env bash
# Phase 9 (GAP-034 / GAP-035 / GAP-046 / GAP-050) — reproducible release gate.
# Runs backend pytest, frontend node:test + production build, Flutter analyze
# + unit/widget tests, real-browser CDP E2E/a11y, and Android debug APK build.
# Machine-readable reports and logs are written to artifacts/qa/.
#
# Usage:
#   ./scripts/verify_release.sh
#   SKIP_APK=1 ./scripts/verify_release.sh   # skip Gradle APK packaging

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QA_DIR="$ROOT/artifacts/qa"
mkdir -p "$QA_DIR"

declare -a STEP_NAMES=()
declare -a STEP_STATUS=()
declare -a STEP_SECONDS=()
declare -a STEP_LOGS=()
FAILED=0

run_step() {
  local name="$1"
  local log="$2"
  shift 2
  local start end rc
  start=$(date +%s)
  echo "=== START $name ($(date +%T)) ==="
  "$@" > "$log" 2>&1
  rc=$?
  end=$(date +%s)
  STEP_NAMES+=("$name")
  STEP_SECONDS+=("$((end - start))")
  STEP_LOGS+=("${log#$ROOT/}")
  if [ "$rc" -eq 0 ]; then
    STEP_STATUS+=("PASS")
    echo "=== PASS  $name ($((end - start))s) ==="
  else
    STEP_STATUS+=("FAIL")
    FAILED=1
    echo "=== FAIL  $name ($((end - start))s, rc=$rc) — see ${log#$ROOT/} ==="
    tail -n 25 "$log"
  fi
}

run_step "backend-pytest" "$QA_DIR/backend_pytest.log" \
  bash -c "cd '$ROOT/Backend' && venv_linux/bin/python3 -m pytest -q --junitxml=../artifacts/qa/backend_junit.xml"

run_step "frontend-node-test" "$QA_DIR/frontend_tests.log" \
  bash -c "cd '$ROOT/Frontend_Website' && npm test"

run_step "frontend-build" "$QA_DIR/frontend_build.log" \
  bash -c "cd '$ROOT/Frontend_Website' && npm run build"

run_step "flutter-analyze" "$QA_DIR/flutter_analyze.log" \
  bash -c "cd '$ROOT/Android_App' && out=\$(flutter analyze 2>&1); rc=\$?; printf '%s\n' \"\$out\"; [ \$rc -eq 0 ] && printf '%s' \"\$out\" | grep -q 'No issues found!'"

run_step "flutter-test" "$QA_DIR/flutter_test.log" \
  bash -c "cd '$ROOT/Android_App' && flutter test --reporter json > ../artifacts/qa/flutter_release_run.json"

run_step "browser-e2e-a11y" "$QA_DIR/browser_e2e.log" \
  node "$ROOT/scripts/e2e_browser_check.mjs"

run_step "browser-e2e-subscriptions" "$QA_DIR/subscription_e2e.log" \
  node "$ROOT/scripts/e2e_subscription_flow.mjs"

if [ "${SKIP_APK:-0}" != "1" ]; then
  run_step "android-debug-apk" "$QA_DIR/flutter_apk_build.log" \
    bash -c "cd '$ROOT/Android_App' && export ANDROID_HOME=\"\${ANDROID_HOME:-\$HOME/Android/Sdk}\" ANDROID_SDK_ROOT=\"\${ANDROID_SDK_ROOT:-\$HOME/Android/Sdk}\" && flutter build apk --debug"
fi

python3 - "$QA_DIR/release_gate_summary.json" "$FAILED" \
  "${STEP_NAMES[@]}" -- "${STEP_STATUS[@]}" -- "${STEP_SECONDS[@]}" -- "${STEP_LOGS[@]}" <<'PY'
import json, sys
from datetime import datetime, timezone

out_path, failed = sys.argv[1], int(sys.argv[2])
rest = sys.argv[3:]
names, rest = rest[:rest.index("--")], rest[rest.index("--") + 1:]
statuses, rest = rest[:rest.index("--")], rest[rest.index("--") + 1:]
seconds, logs = rest[:rest.index("--")], rest[rest.index("--") + 1:]
steps = [
    {"name": n, "status": s, "durationSeconds": int(d), "log": l}
    for n, s, d, l in zip(names, statuses, seconds, logs)
]
summary = {
    "suite": "phase9-release-gate",
    "generatedAt": datetime.now(timezone.utc).isoformat(),
    "status": "FAIL" if failed else "PASS",
    "stepsPassed": sum(1 for s in steps if s["status"] == "PASS"),
    "stepsFailed": sum(1 for s in steps if s["status"] == "FAIL"),
    "totalDurationSeconds": sum(int(d) for d in seconds),
    "steps": steps,
}
with open(out_path, "w", encoding="utf-8") as fh:
    json.dump(summary, fh, indent=2)
    fh.write("\n")
PY

echo ""
echo "Phase 9 release gate summary:"
for i in "${!STEP_NAMES[@]}"; do
  printf '  %-6s %-20s %4ss  (%s)\n' "${STEP_STATUS[$i]}" "${STEP_NAMES[$i]}" "${STEP_SECONDS[$i]}" "${STEP_LOGS[$i]}"
done
echo "Report: artifacts/qa/release_gate_summary.json"
exit "$FAILED"
