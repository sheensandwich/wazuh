#!/bin/bash
# Refresh Wazuh's malicious-ip CDB list from free, keyless feeds.
# Safe by design: a feed that fails or comes back too small is skipped; the list is only replaced when the merged
# result is large enough; private/reserved addresses are always removed; the previous list is kept as .prev.
# Wazuh reads CDB lists only when the manager starts, so restart wazuh-manager afterwards to apply.
set -euo pipefail
LIST_DIR="${LIST_DIR:-/var/ossec/etc/lists/malicious-ioc}"
TARGET="$LIST_DIR/malicious-ip"
ALLOW_FILE="${ALLOW_FILE:-/etc/wazuh-ioc/allow.txt}"   # optional: one IP per line that must never be listed
MIN_TOTAL="${MIN_TOTAL:-5000}"
MAX_TOTAL="${MAX_TOTAL:-150000}"   # size cap: refuse an oversized merged list (currently about 40000)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
log() { echo "$*"; logger -t wazuh-ioc-update "$*" 2>/dev/null || true; }

# name|url|minimum plausible entry count
FEEDS='cins|https://cinsscore.com/list/ci-badguys.txt|1000
blocklist_de|https://lists.blocklist.de/lists/all.txt|5000
et_compromised|https://rules.emergingthreats.net/blockrules/compromised-ips.txt|500'

: > "$tmp/all"
while IFS='|' read -r name url min; do
  if ! curl -fsS -m 90 --retry 2 -o "$tmp/$name.raw" "$url" 2>"$tmp/$name.err"; then
    log "SKIP $name: download failed ($(head -c 120 "$tmp/$name.err"))"; continue
  fi
  grep -oE '^[0-9]{1,3}(\.[0-9]{1,3}){3}' "$tmp/$name.raw" > "$tmp/$name.ips" || true
  n=$(wc -l < "$tmp/$name.ips")
  if [ "$n" -lt "$min" ]; then log "SKIP $name: only $n entries (minimum $min)"; continue; fi
  log "OK   $name: $n entries"
  cat "$tmp/$name.ips" >> "$tmp/all"
done <<< "$FEEDS"

# valid IPv4, public only, de-duplicated
awk -F. '
  $1>255||$2>255||$3>255||$4>255 {next}
  $1==0||$1==10||$1==127||$1>=224 {next}
  $1==172&&$2>=16&&$2<=31 {next}
  $1==192&&$2==168 {next}
  $1==169&&$2==254 {next}
  $1==100&&$2>=64&&$2<=127 {next}
  {print}' "$tmp/all" | sort -u -t. -k1,1n -k2,2n -k3,3n -k4,4n > "$tmp/clean"
if [ -s "$ALLOW_FILE" ]; then grep -vxFf "$ALLOW_FILE" "$tmp/clean" > "$tmp/clean2" || true; mv "$tmp/clean2" "$tmp/clean"; fi

total=$(wc -l < "$tmp/clean")
if [ "$total" -lt "$MIN_TOTAL" ]; then log "ABORT: merged list has $total entries (minimum $MIN_TOTAL); list not changed"; exit 1; fi
if [ "$total" -gt "$MAX_TOTAL" ]; then log "ABORT: merged list has $total entries (maximum $MAX_TOTAL); list not changed"; exit 1; fi

awk '{print $0 ":"}' "$tmp/clean" > "$tmp/new"
if [ -f "$TARGET" ]; then
  cp -p "$TARGET" "$TARGET.prev"
  chown --reference="$TARGET" "$tmp/new" 2>/dev/null || true
  chmod --reference="$TARGET" "$tmp/new"
fi
mv "$tmp/new" "$TARGET"
log "DONE malicious-ip: $total entries written to $TARGET (restart wazuh-manager to load)"
