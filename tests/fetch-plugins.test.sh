#!/usr/bin/env bash
# Tests bin/fetch-plugins.sh against a fake download server.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
fail() { echo "FAIL: $*" >&2; exit 1; }

# Fixture zips and manifests, laid out like dl.edevsh.com.
mkdir -p "$T/src/a11y-baseline" "$T/src/a11y-baseline-pro" "$T/www/v1/free" "$T/www/v1/pro"
echo '<?php // free' > "$T/src/a11y-baseline/a11y-baseline.php"
echo '<?php // pro' > "$T/src/a11y-baseline-pro/a11y-baseline-pro.php"
(cd "$T/src" && zip -qr "$T/www/v1/free/1.0.0.zip" a11y-baseline && zip -qr "$T/www/v1/pro/2.0.0.zip" a11y-baseline-pro)
cp "$T/www/v1/pro/2.0.0.zip" "$T/www/v1/pro/1.9.0.zip"
sha() { sha256sum "$1" | cut -d' ' -f1; }
printf '{"version":"1.0.0","sha256":"%s"}' "$(sha "$T/www/v1/free/1.0.0.zip")" > "$T/www/v1/free/latest.json"
printf '{"version":"2.0.0","sha256":"%s"}' "$(sha "$T/www/v1/pro/2.0.0.zip")" > "$T/www/v1/pro/latest.json"

python3 -I "$ROOT/tests/fake-dl-server.py" "$T/www" "$T/port" &
SERVER=$!
trap 'kill $SERVER 2>/dev/null; rm -rf "$T"' EXIT
for _ in $(seq 1 50); do [ -s "$T/port" ] && break; sleep 0.1; done
URL="http://127.0.0.1:$(cat "$T/port")"

# run <name> [VAR=value...]: runs the script in a fresh WORK, output in $T/<name>.out, env file in $T/<name>.env.
run() {
	local name="$1"; shift
	mkdir -p "$T/$name"
	: > "$T/$name.env"
	env WORK="$T/$name" DOWNLOAD_URL="$URL" GITHUB_ENV="$T/$name.env" LICENSE_KEY=good \
		FREE_VERSION=latest PRO_VERSION=latest FREE_PLUGIN_PATH= PRO_PLUGIN_PATH= "$@" \
		"$ROOT/bin/fetch-plugins.sh" > "$T/$name.out" 2>&1
}
envval() { sed -n "s/^$2=//p" "$T/$1.env"; }

run ok
[ $? = 0 ] || fail "ok: exit $?: $(cat "$T/ok.out")"
grep -qx '::add-mask::good' "$T/ok.out" || fail "masks the license key"
[ -f "$(envval ok FREE_PLUGIN_DIR)/a11y-baseline.php" ] || fail "free plugin unpacked: $(cat "$T/ok.env")"
[ -f "$(envval ok PRO_PLUGIN_DIR)/a11y-baseline-pro.php" ] || fail "pro plugin unpacked"
grep -q 'A11y Baseline 1.0.0, Pro 2.0.0' "$T/ok.out" || fail "says which versions it uses: $(cat "$T/ok.out")"

run pinned PRO_VERSION=1.9.0 FREE_VERSION=1.0.0
[ $? = 0 ] || fail "pinned: $(cat "$T/pinned.out")"
grep -q 'Pro 1.9.0' "$T/pinned.out" || fail "uses the pinned Pro version"

run rejected LICENSE_KEY=stolen
[ $? = 2 ] || fail "a rejected key stops the step with 2"
grep -q '^::error title=A11y Baseline::.*license key' "$T/rejected.out" || fail "explains the rejected key: $(cat "$T/rejected.out")"

run nokey LICENSE_KEY=
[ $? = 2 ] || fail "no key stops the step"

run down LICENSE_KEY=down
[ $? = 0 ] || fail "license server down still scans: $(cat "$T/down.out")"
grep -q '^::warning title=A11y Baseline::' "$T/down.out" || fail "warns when the license server is down"
[ -z "$(envval down PRO_PLUGIN_DIR)" ] || fail "no Pro when the license server is down"
[ -n "$(envval down FREE_PLUGIN_DIR)" ] || fail "free plugin still there"

run missing PRO_VERSION=9.9.9
[ $? = 2 ] || fail "unknown Pro version stops the step"

printf '{"version":"2.0.0","sha256":"%s"}' "$(printf 0%.0s {1..64})" > "$T/www/v1/pro/latest.json"
run badsha
[ $? = 2 ] || fail "checksum mismatch stops the step"
grep -qi 'checksum' "$T/badsha.out" || fail "says the checksum did not match"

mkdir -p "$T/local/free" "$T/local/pro"
run local FREE_PLUGIN_PATH="$T/local/free" PRO_PLUGIN_PATH="$T/local/pro" LICENSE_KEY= DOWNLOAD_URL=http://127.0.0.1:1
[ $? = 0 ] || fail "local paths need no download: $(cat "$T/local.out")"
[ "$(envval local FREE_PLUGIN_DIR)" = "$T/local/free" ] && [ "$(envval local PRO_PLUGIN_DIR)" = "$T/local/pro" ] || fail "uses the local paths"

echo "fetch-plugins: ok"
