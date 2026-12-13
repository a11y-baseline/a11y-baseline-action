#!/usr/bin/env bash
# Tests the wp-cli calls of bin/setup-wordpress.sh with fake php, curl and unzip.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'kill "$(cat "$T/work/server.pid" 2>/dev/null)" 2>/dev/null; rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

mkdir -p "$T/bin" "$T/free" "$T/pro" "$T/theme"
cat > "$T/bin/php" <<'FAKE'
#!/usr/bin/env bash
if [ "$1" = -S ]; then exec sleep 30; fi
site="${2#--path=}"
shift 2 # wp-cli.phar --path=...
[ "$*" = "core download --quiet" ] && mkdir -p "$site/wp-content/plugins" "$site/wp-content/themes"
echo "$*" >> "$CALLS"
FAKE
cat > "$T/bin/curl" <<'FAKE'
#!/usr/bin/env bash
case "$*" in *-o*) ;; *) exit 0 ;; esac # the readiness check succeeds at once
FAKE
cat > "$T/bin/unzip" <<'FAKE'
#!/usr/bin/env bash
mkdir -p "${@: -1}/sqlite-database-integration" && echo '{SQLITE_IMPLEMENTATION_FOLDER_PATH}' > "${@: -1}/sqlite-database-integration/db.copy"
FAKE
chmod +x "$T/bin/"*
run() { env PATH="$T/bin:$PATH" CALLS="$T/calls" WORK="$T/work" URL=http://127.0.0.1:8089 PROJECT_TYPE=theme \
	PROJECT_PATH="$T/theme" FREE_PLUGIN_DIR="$T/free" "$@" "$ROOT/bin/setup-wordpress.sh" > "$T/out" 2>&1; }

run PRO_PLUGIN_DIR="$T/pro" || fail "setup: $(cat "$T/out")"
grep -qx 'option update siteurl http://127.0.0.1:8089 --quiet' "$T/calls" || fail "siteurl is the site URL, so redirects work: $(cat "$T/calls")"
grep -qx 'option update home http://127.0.0.1:8089 --quiet' "$T/calls" || fail "home is the site URL"
grep -qx 'plugin activate a11y-baseline --quiet' "$T/calls" || fail "activates the free plugin"
grep -qx 'plugin activate a11y-baseline-pro --quiet' "$T/calls" || fail "activates Pro"
grep -qx 'theme activate theme --quiet' "$T/calls" || fail "activates the theme"

kill "$(cat "$T/work/server.pid")" 2>/dev/null; rm -rf "$T/work" "$T/calls"
run PRO_PLUGIN_DIR= || fail "free only: $(cat "$T/out")"
if grep -q 'a11y-baseline-pro' "$T/calls"; then fail "free only: no Pro"; fi
echo "setup-wordpress: ok"

# A failed download names the URL instead of a bare curl exit code.
kill "$(cat "$T/work/server.pid" 2>/dev/null)" 2>/dev/null; rm -rf "$T/work" "$T/calls"
cat > "$T/bin/curl" <<'FAKE'
#!/usr/bin/env bash
case "$*" in *sqlite*) exit 22 ;; *-o*) ;; *) exit 0 ;; esac
FAKE
run PRO_PLUGIN_DIR=
code=$?
[ "$code" = 2 ] || fail "a failed download exits 2, not $code"
grep -q '^::error title=A11y Baseline::Could not download https://downloads.wordpress.org/plugin/sqlite-database-integration' "$T/out" || fail "names the URL: $(cat "$T/out")"
echo "setup-wordpress download errors: ok"
