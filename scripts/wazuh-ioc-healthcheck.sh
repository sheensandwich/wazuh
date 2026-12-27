#!/bin/bash
# After the daily IOC list reload, confirm the manager really came back.
# Waits up to 120 s for remoted (1514/tcp) and the API (55000/tcp) to listen.
# On failure: logs a crit line to the journal and exits 1, so the unit shows as failed.
for i in $(seq 1 24); do
  if ss -ltn | grep -qE ':1514\b' && ss -ltn | grep -qE ':55000\b'; then
    echo "OK manager healthy after reload (1514 and 55000 listening)"
    exit 0
  fi
  sleep 5
done
missing=""
ss -ltn | grep -qE ':1514\b'  || missing="$missing 1514"
ss -ltn | grep -qE ':55000\b' || missing="$missing 55000"
msg="CRITICAL manager NOT healthy after reload; not listening:$missing. Check /var/ossec/logs/ossec.log for CRITICAL"
echo "$msg"
logger -p user.crit -t wazuh-ioc-update "$msg"
exit 1
