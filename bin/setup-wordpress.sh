#!/usr/bin/env bash
# Starts a throwaway WordPress (SQLite, PHP built-in server) for the A11y Baseline GitHub Action.
# Env: WORK (dir), URL (http://127.0.0.1:PORT), PROJECT_PATH, PROJECT_TYPE (theme|plugin|none),
#      FREE_PLUGIN_DIR (the free plugin), PRO_PLUGIN_DIR (the Pro add-on; empty for a free-only scan),
#      CONTENT (optional WXR file to import).
set -euo pipefail

: "${WORK:?}" "${URL:?}" "${FREE_PLUGIN_DIR:?}"
PROJECT_TYPE="${PROJECT_TYPE:-none}"
SITE="$WORK/site"
WP_CLI_VERSION="2.12.0"
mkdir -p "$SITE"

# download <url> <file>: retries, and names the URL when it still fails.
download() {
	curl -sSfL --retry 3 --retry-all-errors -o "$2" "$1" || {
		echo "::error title=A11y Baseline::Could not download $1"
		exit 2
	}
}

download "https://github.com/wp-cli/wp-cli/releases/download/v${WP_CLI_VERSION}/wp-cli-${WP_CLI_VERSION}.phar" "$WORK/wp-cli.phar"
wp() { php "$WORK/wp-cli.phar" --path="$SITE" "$@"; }

wp core download --quiet
download https://downloads.wordpress.org/plugin/sqlite-database-integration.latest-stable.zip "$WORK/sqlite.zip"
unzip -q "$WORK/sqlite.zip" -d "$SITE/wp-content/plugins"
SQLITE_DIR="$SITE/wp-content/plugins/sqlite-database-integration"
sed -e "s#{SQLITE_IMPLEMENTATION_FOLDER_PATH}#$SQLITE_DIR#" -e "s#{SQLITE_PLUGIN}#sqlite-database-integration/load.php#" \
	"$SQLITE_DIR/db.copy" > "$SITE/wp-content/db.php"

wp config create --dbname=wp --dbuser=wp --dbpass=wp --skip-check --quiet
wp core install --url="$URL" --title="A11y Baseline" --admin_user=admin --admin_password="$(openssl rand -hex 12)" --admin_email=admin@example.com --skip-email --quiet
# wp-cli derives siteurl from --path, which breaks redirects after a form post; serve everything from $URL.
wp option update siteurl "$URL" --quiet
wp option update home "$URL" --quiet

ln -s "$(cd "$FREE_PLUGIN_DIR" && pwd)" "$SITE/wp-content/plugins/a11y-baseline"
wp plugin activate a11y-baseline --quiet
if [ -n "${PRO_PLUGIN_DIR:-}" ]; then
	ln -s "$(cd "$PRO_PLUGIN_DIR" && pwd)" "$SITE/wp-content/plugins/a11y-baseline-pro"
	wp plugin activate a11y-baseline-pro --quiet
fi

case "$PROJECT_TYPE" in
	theme)
		NAME="$(basename "$(cd "$PROJECT_PATH" && pwd)")"
		ln -s "$(cd "$PROJECT_PATH" && pwd)" "$SITE/wp-content/themes/$NAME"
		wp theme activate "$NAME" --quiet
		;;
	plugin)
		NAME="$(basename "$(cd "$PROJECT_PATH" && pwd)")"
		ln -s "$(cd "$PROJECT_PATH" && pwd)" "$SITE/wp-content/plugins/$NAME"
		wp plugin activate "$NAME" --quiet
		;;
	none) ;;
	*) echo "Unknown project-type: $PROJECT_TYPE (use theme, plugin or none)" >&2; exit 2 ;;
esac

if [ -n "${CONTENT:-}" ]; then
	wp plugin install wordpress-importer --activate --quiet
	wp import "$CONTENT" --authors=create --quiet
fi

php -S "${URL#http://}" -t "$SITE" > "$WORK/server.log" 2>&1 &
echo $! > "$WORK/server.pid"
for _ in $(seq 1 50); do curl -sf -o /dev/null "$URL/" && exit 0; sleep 0.2; done
echo "WordPress did not start; server log:" >&2
cat "$WORK/server.log" >&2
exit 2
