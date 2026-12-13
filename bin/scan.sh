#!/usr/bin/env bash
# Runs `wp a11y scan` once for the GitHub Action: annotations on stdout, Markdown summary, JUnit and SARIF files.
# Env: WORK, URL, BASELINE, PAGES (comma/newline separated paths or URLs), SKIP, JUNIT_PATH, SARIF_PATH, HTML_PATH.
# Exits with the scan's status: 0 no new issues, 1 new issues, 2 error.
set -uo pipefail

: "${WORK:?}" "${URL:?}"
wp() { php "$WORK/wp-cli.phar" --path="$WORK/site" "$@"; }

args=(a11y scan --format=github)

pages=""
while IFS= read -r page; do
	page="$(echo "$page" | xargs)"
	[ -z "$page" ] && continue
	case "$page" in
		http://*|https://*) ;;
		/*) page="$URL$page" ;;
		*) page="$URL/$page" ;;
	esac
	pages="${pages:+$pages,}$page"
done < <(printf '%s\n' "${PAGES:-}" | tr ',' '\n')
[ -n "$pages" ] && args+=("--page=$pages")
[ -n "${SKIP:-}" ] && args+=("--skip=$SKIP")

if [ -n "${BASELINE:-}" ] && [ -f "$BASELINE" ]; then
	args+=("--baseline=$BASELINE")
elif [ -n "${BASELINE:-}" ]; then
	echo "::warning title=A11y Baseline::Baseline file $BASELINE not found, so every issue counts as new. Create it with: wp a11y scan --baseline=$BASELINE --update-baseline"
fi

report="markdown:$WORK/summary.md"
[ -n "${JUNIT_PATH:-}" ] && report="$report,junit:$JUNIT_PATH"
[ -n "${SARIF_PATH:-}" ] && report="$report,sarif:$SARIF_PATH"
[ -n "${HTML_PATH:-}" ] && report="$report,html:$HTML_PATH"
args+=("--report=$report")

wp "${args[@]}"
code=$?

if [ -f "$WORK/summary.md" ] && [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
	cat "$WORK/summary.md" >> "$GITHUB_STEP_SUMMARY"
fi
if [ -n "${GITHUB_OUTPUT:-}" ]; then
	echo "exit-code=$code" >> "$GITHUB_OUTPUT"
fi
exit "$code"
