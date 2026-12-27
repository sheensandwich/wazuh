#!/bin/bash
set -euo pipefail
D=/var/ossec/etc/lists/malicious-ioc
T=$D/malicious-domains
C=$D/malicious-domains.curated
URL=https://malware-filter.gitlab.io/malware-filter/urlhaus-filter-domains.txt
tmp=$(mktemp -d); trap "rm -rf $tmp" EXIT
[ -f "$C" ] || cp -p "$T" "$C"
curl -fsS -m 90 --retry 2 -o "$tmp/raw" "$URL"
grep -vE "^#|^$" "$tmp/raw" | tr A-Z a-z | grep -E "^[a-z0-9._-]+[.][a-z0-9-]+$" > "$tmp/feed"
n=$(wc -l < "$tmp/feed")
if [ "$n" -lt 5000 ]; then logger -t wazuh-ioc-update "ABORT domains: feed has $n entries"; exit 1; fi
{ cat "$tmp/feed"; sed "s/:\$//" "$C"; } | sort -u | awk "{print \$0 \":\"}" > "$tmp/new"
m=$(wc -l < "$tmp/new")
if [ "$m" -gt 100000 ]; then logger -t wazuh-ioc-update "ABORT domains: merged list has $m entries (maximum 100000); list not changed"; exit 1; fi
cp -p "$T" "$T.prev"
chown --reference="$T" "$tmp/new"; chmod --reference="$T" "$tmp/new"
mv "$tmp/new" "$T"
logger -t wazuh-ioc-update "DONE malicious-domains: $(wc -l < "$T") entries"
