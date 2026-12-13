#!/usr/bin/env bash
# Tests the arguments bin/scan.sh passes to `wp a11y scan`, with a fake php that records them.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

mkdir "$T/bin"
cat > "$T/bin/php" <<'FAKE'
#!/usr/bin/env bash
shift 2 # wp-cli.phar --path=...
printf '%s\n' "$@" > "$ARGS"
exit "${FAKE_EXIT:-0}"
FAKE
chmod +x "$T/bin/php"
run() { env PATH="$T/bin:$PATH" ARGS="$T/args" WORK="$T" URL=http://127.0.0.1:8089 BASELINE= PAGES= SKIP= \
	JUNIT_PATH=j.xml SARIF_PATH=a.sarif HTML_PATH=r.html GITHUB_STEP_SUMMARY="$T/summary" GITHUB_OUTPUT="$T/out" "$@" \
	"$ROOT/bin/scan.sh" > "$T/stdout" 2>&1; }

run PRO_PLUGIN_DIR="$T/pro"
grep -qx -- '--format=github' "$T/args" || fail "Pro: GitHub annotations"
grep -q -- '^--report=markdown:.*,junit:j.xml,sarif:a.sarif,html:r.html$' "$T/args" || fail "Pro: reports: $(cat "$T/args")"

run PRO_PLUGIN_DIR= FAKE_EXIT=1
grep -qx -- '--format=table' "$T/args" || fail "free only: table output: $(cat "$T/args")"
if grep -q -- '--report' "$T/args"; then fail "free only: no Pro reports"; fi
grep -qx 'exit-code=1' "$T/out" || fail "free only: keeps the exit code"
grep -qi 'free plugin only' "$T/summary" || fail "free only: says so in the job summary"

echo "scan: ok"
