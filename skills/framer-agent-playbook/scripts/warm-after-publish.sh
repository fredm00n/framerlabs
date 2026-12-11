#!/bin/sh
# Warm a Framer site right after a publish, so no visitor, crawler or link preview gets a page
# before Framer has built it.
#
# Right after a publish, a page Framer has not optimised yet answers its first request with an
# empty shell of about 24 to 26 KB: <div id="main"></div>, the site's default title and
# description, no H1, and ssg-status;desc="spa-fallback-optimized" in the server-timing header.
# A later request gets the whole page (ssg-status;desc="optimized"). This script requests every
# address in the site's sitemap, then requests the shells again every INTERVAL seconds until all
# of them come back whole.
#
# When:    after publishing a live site to its production domain, or when the user asks. Previews,
#          staging and experiments do not need it: nobody else loads their pages.
# Usage:   sh warm-after-publish.sh https://example.com [ROUNDS] [INTERVAL]
#          ROUNDS defaults to 10, INTERVAL to 30 seconds, so it gives up after about five minutes.
# Works:   on any published address, since the sitemap is read from the address you give. Needs sh, curl, grep, sed and xargs: macOS, Linux,
#          WSL or Git Bash.
# Exit:    0 when every page is whole, 1 on a usage or sitemap error, 2 when some pages are still
#          a shell after the last round (they are listed).
#
# Part of the framer-agent-playbook skill: https://github.com/fredm00n/framerlabs

BASE=$(printf '%s' "${1:-}" | sed 's:/*$::')
ROUNDS=${2:-10}
INTERVAL=${3:-30}
PARALLEL=${WARM_PARALLEL:-6}   # requests in flight at once
SHELL_BYTES=30000              # without an ssg-status header, smaller than this counts as a shell

case "$BASE" in
  http://*|https://*) ;;
  *) echo "usage: sh $0 https://example.com [rounds] [interval-seconds]" >&2; exit 1 ;;
esac

TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT INT TERM

locs() { grep -o '<loc>[^<]*' | sed 's/<loc>//; s/&amp;/\&/g' | tr -d '\r' | sed 's/[[:space:]]*$//'; }

# Read the sitemap. A sitemap index lists more sitemaps: read each of them too.
if ! curl -fsSL "$BASE/sitemap.xml" -o "$TMP/sitemap.xml"; then
  echo "could not read $BASE/sitemap.xml" >&2; exit 1
fi
if grep -q '<sitemapindex' "$TMP/sitemap.xml"; then
  locs < "$TMP/sitemap.xml" | while read -r s; do curl -fsSL "$s"; echo; done | locs
else
  locs < "$TMP/sitemap.xml"
fi | sort -u > "$TMP/todo"

total=$(wc -l < "$TMP/todo" | tr -d ' ')
[ "$total" -gt 0 ] || { echo "no addresses in $BASE/sitemap.xml" >&2; exit 1; }
echo "$total addresses in the sitemap"

# One request: say SHELL with the address if it came back as a shell, ERR if it failed.
check='
  h=$(curl -s -L -o /dev/null -D - -w "\nWARM_SIZE %{size_download} %{http_code}\n" "$2")
  size=$(printf "%s\n" "$h" | sed -n "s/^WARM_SIZE \([0-9]*\) .*/\1/p")
  code=$(printf "%s\n" "$h" | sed -n "s/^WARM_SIZE [0-9]* \([0-9]*\)/\1/p")
  ssg=$(printf "%s\n" "$h" | tr -d "\r" | grep -i "^server-timing:" | grep -o "ssg-status;desc=\"[^\"]*\"" | tail -n 1)
  [ "$code" = 200 ] || { echo "ERR $code $2"; exit 0; }
  case "$ssg" in
    *fallback*) echo "SHELL $2" ;;
    *optimized*) ;;
    *) [ "${size:-0}" -lt "$1" ] && echo "SHELL $2" ;;
  esac
  exit 0
'

round=1
while :; do
  tr '\n' '\0' < "$TMP/todo" |
    xargs -0 -n 1 -P "$PARALLEL" sh -c "$check" warm "$SHELL_BYTES" > "$TMP/out"
  if [ "$round" -eq 1 ] && grep -q '^ERR ' "$TMP/out"; then
    echo "not answering 200 (left out):"
    sed -n 's/^ERR /  /p' "$TMP/out"
  fi
  sed -n 's/^SHELL //p' "$TMP/out" | sort -u > "$TMP/todo"
  left=$(wc -l < "$TMP/todo" | tr -d ' ')
  echo "round $round: $left of $total still a shell"
  [ "$left" -eq 0 ] && { echo "all whole"; exit 0; }
  [ "$round" -ge "$ROUNDS" ] && break
  round=$((round + 1))
  sleep "$INTERVAL"
done

echo "still a shell after $ROUNDS rounds (run it again, or check these by hand):"
cat "$TMP/todo"
exit 2
