#!/usr/bin/env bash
# Gets the free A11y Baseline plugin and the Pro add-on for the Action from the download server.
# The Pro zip needs the customer's license key. Sets FREE_PLUGIN_DIR and PRO_PLUGIN_DIR in $GITHUB_ENV.
#
# Env: WORK, DOWNLOAD_URL, LICENSE_KEY, FREE_VERSION, PRO_VERSION (a version or "latest"),
#      FREE_PLUGIN_PATH, PRO_PLUGIN_PATH (local checkouts that skip the download; for testing).
# Exits 0, or 2 when the scan cannot run: no key, a rejected key, a missing version, a bad checksum.
# When the license server cannot be reached, it warns and leaves PRO_PLUGIN_DIR empty (free-only scan).
set -uo pipefail

: "${WORK:?}" "${DOWNLOAD_URL:?}" "${GITHUB_ENV:?}"
DOWNLOAD_URL="${DOWNLOAD_URL%/}"
mkdir -p "$WORK/plugins"

error() { echo "::error title=A11y Baseline::$*"; exit 2; }
warn() { echo "::warning title=A11y Baseline::$*"; }
export_dir() { echo "$1=$2" >> "$GITHUB_ENV"; }

if [ -n "${LICENSE_KEY:-}" ]; then
	echo "::add-mask::$LICENSE_KEY"
fi

# resolve <kind> <version>: prints "<version> <sha256 or empty>".
resolve() {
	local manifest
	if [ "$2" != latest ]; then
		echo "$2 "
		return
	fi
	manifest="$(curl -sSf --retry 3 "$DOWNLOAD_URL/v1/$1/latest.json")" || return 1
	python3 -Ic 'import json,sys; m=json.loads(sys.argv[1]); print(m["version"], m.get("sha256", ""))' "$manifest"
}

# unpack <zip> <sha256 or empty> <slug>: sets UNPACKED to the plugin folder.
unpack() {
	if [ -n "$2" ] && [ "$(sha256sum "$1" | cut -d' ' -f1)" != "$2" ]; then
		error "The checksum of $(basename "$1") does not match the download server's manifest."
	fi
	rm -rf "$WORK/plugins/$3"
	unzip -q "$1" -d "$WORK/plugins" || error "Could not unpack $(basename "$1")."
	[ -d "$WORK/plugins/$3" ] || error "$(basename "$1") does not contain $3/."
	UNPACKED="$WORK/plugins/$3"
}

# Free plugin.
if [ -n "${FREE_PLUGIN_PATH:-}" ]; then
	free_dir="$(cd "$FREE_PLUGIN_PATH" && pwd)"
	free_version=local
else
	read -r free_version free_sha < <(resolve free "${FREE_VERSION:-latest}") || error "Could not reach $DOWNLOAD_URL to get the A11y Baseline plugin."
	zip="$WORK/a11y-baseline-$free_version.zip"
	curl -sSf --retry 3 -o "$zip" "$DOWNLOAD_URL/v1/free/$free_version.zip" || error "Could not download A11y Baseline $free_version."
	unpack "$zip" "$free_sha" a11y-baseline
	free_dir="$UNPACKED"
fi
export_dir FREE_PLUGIN_DIR "$free_dir"

# Pro add-on.
if [ -n "${PRO_PLUGIN_PATH:-}" ]; then
	export_dir PRO_PLUGIN_DIR "$(cd "$PRO_PLUGIN_PATH" && pwd)"
	echo "A11y Baseline $free_version, Pro local"
	exit 0
fi
[ -n "${LICENSE_KEY:-}" ] || error "Set license-key to your A11y Baseline Pro license key, stored as a secret (for example secrets.A11Y_BASELINE_LICENSE)."

if ! read -r pro_version pro_sha < <(resolve pro "${PRO_VERSION:-latest}"); then
	warn "The download server could not be reached, so this run uses the free plugin only, without the Pro reports."
	export_dir PRO_PLUGIN_DIR ""
	exit 0
fi
zip="$WORK/a11y-baseline-pro-$pro_version.zip"
status="$(curl -sS --retry 3 -o "$zip" -w '%{http_code}' -H "Authorization: Bearer $LICENSE_KEY" "$DOWNLOAD_URL/v1/pro/$pro_version.zip")" || status=000
case "$status" in
	200) ;;
	401|403) error "The license key was rejected: it is not an active A11y Baseline Pro license key. Check the secret, or renew the license." ;;
	404) error "A11y Baseline Pro $pro_version does not exist. Check the pro-version input." ;;
	*)
		warn "The license server could not check the key (HTTP $status), so this run uses the free plugin only, without the Pro reports."
		export_dir PRO_PLUGIN_DIR ""
		exit 0
		;;
esac
unpack "$zip" "$pro_sha" a11y-baseline-pro
rm -f "$zip"
export_dir PRO_PLUGIN_DIR "$UNPACKED"
echo "A11y Baseline $free_version, Pro $pro_version"
