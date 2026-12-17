#!/bin/sh
# Install PHP extensions and leave no compiler behind.
# Usage, as root in a Dockerfile: laraoci-add-extension <extension>...
set -eu

[ $# -gt 0 ] || { echo "usage: laraoci-add-extension <extension>..." >&2; exit 2; }
[ "$(id -u)" = 0 ] || { echo "laraoci-add-extension: needs USER root" >&2; exit 2; }
command -v install-php-extensions >/dev/null || {
  echo "laraoci-add-extension: install-php-extensions is missing, see https://github.com/laraoci/images#adding-a-php-extension" >&2; exit 2; }

export DEBIAN_FRONTEND=noninteractive
manual=$(apt-mark showmanual)

apt-get update
# shellcheck disable=SC2086 # PHPIZE_DEPS is a list
apt-get install -y --no-install-recommends $PHPIZE_DEPS
install-php-extensions "$@"

# The installer marks every package as manually installed, so apt would keep
# the compiler. Restore the old marks and add the libraries PHP links to.
linked=$(find /usr/local -type f \( -perm /111 -o -name '*.so' \) -exec ldd {} + 2>/dev/null \
  | awk '$2 == "=>" && $3 ~ /^\// { sub(/^\/(usr\/)?/, "*/", $3); print $3 }' | sort -u \
  | xargs -r dpkg-query -S 2>/dev/null | sed -n '/^diversion/!s/:.*//p' | sort -u)
apt-mark auto '.*' >/dev/null
# shellcheck disable=SC2086 # both are lists
apt-mark manual $manual $linked >/dev/null

if [ -d /etc/ImageMagick-7 ]; then
  cp /usr/local/share/laraoci/imagemagick-policy.xml /etc/ImageMagick-7/policy.xml
  apt-mark manual fonts-urw-base35 >/dev/null # default font for text
  apt-get purge -y ghostscript 'libgs[0-9]*' libgs-common poppler-data
fi
apt-get purge -y --auto-remove
rm -rf /var/lib/apt/lists/*

# A missing library only shows up as a warning when PHP starts.
warnings=$(php -d display_startup_errors=1 -d error_log= -m 2>&1 >/dev/null)
[ -z "$warnings" ] || { echo "$warnings" >&2; exit 1; }
