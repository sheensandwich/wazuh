#!/bin/bash
# Refresh Wazuh's malware-sha256 CDB list from the MalwareBazaar "recent" export (needs a free abuse.ch Auth-Key).
# The key is read from /etc/wazuh-ioc/abusech.key (root-only) and never logged. New hashes are added to the existing
# list (union), so older hashes stay. The list is only replaced if the download looks sane; previous copy kept as .prev.
set -euo pipefail
D=/var/ossec/etc/lists/malicious-ioc
T=$D/malware-sha256
KEYFILE=${KEYFILE:-/etc/wazuh-ioc/abusech.key}
MIN=${MIN:-500}
MAX_FEED=${MAX_FEED:-20000}      # size cap on one download (normally about 2000)
MAX_TOTAL=${MAX_TOTAL:-500000}   # size cap on the merged list
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
log() { echo "$*"; logger -t wazuh-ioc-update "$*" 2>/dev/null || true; }
[ -s "$KEYFILE" ] || { log "ABORT hashes: no key in $KEYFILE"; exit 1; }
K=$(cat "$KEYFILE")
curl -fsS -m 120 --retry 2 -o "$tmp/raw" "https://mb-api.abuse.ch/v2/files/exports/$K/recent.csv" 2>"$tmp/err" \
  || { log "ABORT hashes: download failed ($(sed 's#exports/[^/]*/#exports/KEY/#' "$tmp/err" | head -c 120))"; exit 1; }
# column 2 = sha256_hash (quoted); keep 64-hex values only
grep -v '^#' "$tmp/raw" | cut -d, -f2 | tr -d '" \r' | tr A-F a-f | grep -E '^[0-9a-f]{64}$' > "$tmp/feed" || true
n=$(wc -l < "$tmp/feed")
if [ "$n" -lt "$MIN" ]; then log "ABORT hashes: feed has $n entries (minimum $MIN); list not changed"; exit 1; fi
if [ "$n" -gt "$MAX_FEED" ]; then log "ABORT hashes: feed has $n entries (maximum $MAX_FEED); list not changed"; exit 1; fi
touch "$tmp/old"; [ -f "$T" ] && sed 's/:$//' "$T" > "$tmp/old"
sort -u "$tmp/feed" "$tmp/old" | awk '{print $0 ":"}' > "$tmp/new"
m=$(wc -l < "$tmp/new")
if [ "$m" -gt "$MAX_TOTAL" ]; then log "ABORT hashes: merged list has $m entries (maximum $MAX_TOTAL); list not changed"; exit 1; fi
if [ -f "$T" ]; then
  cp -p "$T" "$T.prev"; chown --reference="$T" "$tmp/new"; chmod --reference="$T" "$tmp/new"
else
  chown --reference="$D/malicious-domains" "$tmp/new"; chmod --reference="$D/malicious-domains" "$tmp/new"
fi
mv "$tmp/new" "$T"
log "DONE malware-sha256: $(wc -l < "$T") entries ($n from feed)"
