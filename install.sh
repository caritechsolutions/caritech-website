#!/usr/bin/env bash
# Puts the Caritech Solutions website on this server and adds it to nginx, beside the sites already here.
# Safe to run again: it refreshes the pages and leaves every other site alone. If nginx rejects the new
# site, the change is undone and nginx is not reloaded.
#   curl -fsSL https://raw.githubusercontent.com/caritechsolutions/caritech-website/main/install.sh | sudo bash
set -euo pipefail

DOMAIN="${DOMAIN:-caritech.net}"
WEB_ROOT="${WEB_ROOT:-/var/www/html/caritech}"
NGINX_DIR="${NGINX_DIR:-/etc/nginx}"
SOURCE="${SOURCE:-https://codeload.github.com/caritechsolutions/caritech-website/tar.gz/refs/heads/main}"
NGINX="${NGINX:-nginx}"
RELOAD="${RELOAD:-systemctl reload nginx}"
CHECK_URL="${CHECK_URL:-http://127.0.0.1/}"

say() { printf '\n== %s\n' "$1"; }
fail() { printf '\nSTOPPED: %s\n' "$1" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || fail "run this with sudo."
command -v "$NGINX" >/dev/null 2>&1 || fail "nginx is not installed on this server."
[ -d "$NGINX_DIR/sites-enabled" ] || fail "$NGINX_DIR/sites-enabled not found."

say "Fetching the site"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
if [ -d "$SOURCE" ]; then cp -a "$SOURCE/site" "$TMP/site"
else
  curl -fsSL "$SOURCE" -o "$TMP/site.tgz" || fail "could not download the site."
  mkdir "$TMP/x" && tar -xzf "$TMP/site.tgz" -C "$TMP/x" --strip-components=1
  mv "$TMP/x/site" "$TMP/site"
fi
[ -s "$TMP/site/index.html" ] || fail "the download has no index.html."
grep -q "Caritech Solutions" "$TMP/site/index.html" || fail "the download is not the Caritech site."

say "Copying pages to $WEB_ROOT"
mkdir -p "$WEB_ROOT"
# Only this site's own folder is touched. Old copies of these files are replaced; nothing else is removed.
cp -a "$TMP/site/." "$WEB_ROOT/"
chown -R www-data:www-data "$WEB_ROOT" 2>/dev/null || true
find "$WEB_ROOT" -type d -exec chmod 755 {} + ; find "$WEB_ROOT" -type f -exec chmod 644 {} +
echo "  $(find "$WEB_ROOT" -type f | wc -l) files"

say "Adding $DOMAIN to nginx"
mkdir -p "$NGINX_DIR/sites-available"
CONF="$NGINX_DIR/sites-available/$DOMAIN"; LINK="$NGINX_DIR/sites-enabled/$DOMAIN"
HAD_CONF=0; [ -e "$CONF" ] && { HAD_CONF=1; cp -a "$CONF" "$TMP/conf.bak"; }
HAD_LINK=0; [ -e "$LINK" ] || [ -L "$LINK" ] && HAD_LINK=1
if [ "$HAD_LINK" -eq 1 ] && [ ! -L "$LINK" ]; then fail "$LINK exists and is a file this script did not make. Nothing was changed in nginx."; fi
# The IPv6 line is only written where the server has IPv6, as nginx refuses it otherwise.
V6=""; [ -s /proc/net/if_inet6 ] && V6="listen [::]:80;"
cat > "$CONF" <<NGX
# $DOMAIN, the Caritech Solutions company website (plain pages, no PHP). Made by install.sh; edits here are
# replaced the next time it runs. HTTPS is handled in front of this server by Nginx Proxy Manager.
server {
    listen 80;
    $V6
    server_name $DOMAIN www.$DOMAIN;

    root $WEB_ROOT;
    index index.html;
    charset utf-8;
    server_tokens off;

    add_header X-Content-Type-Options "nosniff" always;
    add_header X-Frame-Options "DENY" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;
    add_header Content-Security-Policy "default-src 'none'; style-src 'self'; font-src 'self'; img-src 'self' data:; script-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'" always;

    gzip on;
    gzip_types text/css image/svg+xml application/xml text/plain;

    error_page 404 /404.html;
    location = /404.html { internal; }

    location / { try_files \$uri \$uri/ =404; }
    location /fonts/ { expires 30d; try_files \$uri =404; }
    location ~ /\. { return 404; }
}
NGX
ln -sfn "$CONF" "$LINK"

undo() {
  if [ "$HAD_CONF" -eq 1 ]; then cp -a "$TMP/conf.bak" "$CONF"; else rm -f "$CONF"; fi
  [ "$HAD_LINK" -eq 1 ] || rm -f "$LINK"
}
if ! "$NGINX" -t >"$TMP/test.log" 2>&1; then
  cat "$TMP/test.log" >&2; undo
  fail "nginx did not accept the new site, so it was removed again and nginx was not reloaded. The other sites are untouched."
fi
$RELOAD || { undo; fail "nginx would not reload; the new site was removed again."; }

say "Checking"
# nginx takes a moment to swap to the new configuration, so the test is tried a few times.
ok=0
for _ in 1 2 3 4 5 6; do
  if out="$(curl -fsS -m 10 -H "Host: $DOMAIN" "$CHECK_URL" 2>/dev/null)" && printf '%s' "$out" | grep -q "Caritech Solutions"; then ok=1; break; fi
  sleep 1
done
if [ "$ok" -eq 1 ]; then
  echo "  OK: this server answers for $DOMAIN with the Caritech page."
else
  echo "  NOT CONFIRMED: nginx accepted the site but the test request did not return the page. Send this whole output back."
fi
echo
echo "CARITECH-SITE installed: $DOMAIN -> $WEB_ROOT (nginx port 80)"
