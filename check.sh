#!/usr/bin/env bash
# Prints one PASS/FAIL line per check and exits 1 if any fails. Checks only what anyone on the internet can see.
set -uo pipefail

CERT_MIN_DAYS="${CERT_MIN_DAYS:-14}"
failed=0
report() { # name ok detail
  if [ "$2" = 1 ]; then echo "PASS  $1 ($3)"; else echo "FAIL  $1 ($3)"; failed=1; fi
}

http_check() { # name url expected-status [body-substring]
  local body status
  body="$(mktemp)"
  status="$(curl -sS -o "$body" -w '%{http_code}' --max-time 20 "$2" 2>/dev/null || echo 000)"
  if [ "$status" != "$3" ]; then
    report "$1" 0 "HTTP $status"
  elif [ -n "${4:-}" ] && ! grep -q "$4" "$body"; then
    report "$1" 0 "HTTP $status, unexpected content"
  else
    report "$1" 1 "HTTP $status"
  fi
  rm -f "$body"
}

header_check() { # name url header-line
  if curl -sSI --max-time 20 "$2" 2>/dev/null | tr -d '\r' | grep -qi "^$3"; then report "$1" 1 "present"
  else report "$1" 0 "missing"; fi
}

cert_check() { # host
  local end days
  end="$(echo | timeout 20 openssl s_client -servername "$1" -connect "$1:443" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)"
  if [ -z "$end" ]; then report "$1 certificate" 0 "unreadable"; return; fi
  days=$(( ($(date -d "$end" +%s) - $(date +%s)) / 86400 ))
  report "$1 certificate" "$([ "$days" -ge "$CERT_MIN_DAYS" ] && echo 1 || echo 0)" "$days days left"
}

http_check "crm (Twenty)" https://crm.lumenssur.com/healthz 200 '"status":"ok"'
http_check "proyectos (staff app)" https://proyectos.lumenssur.com/ 200 '<div id="root"'
http_check "proyectos API" https://proyectos.lumenssur.com/csrf-token 200
http_check "clientes (portal)" https://clientes.lumenssur.com/ 200 '<div id="root"'
header_check "clientes email links stay private" https://clientes.lumenssur.com/accion/monitor 'x-robots-tag: noindex'
for host in crm.lumenssur.com proyectos.lumenssur.com clientes.lumenssur.com; do cert_check "$host"; done

# The server publishes its own checks (containers, emails, disk, memory, backups) at a secret URL every 5 minutes.
server_check() {
  local status updated age
  status="$(curl -sS --fail --max-time 20 "$HEALTH_URL" 2>/dev/null)"
  if [ -z "$status" ]; then report "server health" 0 "unreachable"; return; fi
  updated="$(sed -n 's/^updated=//p' <<<"$status")"
  age=$(( ($(date +%s) - ${updated:-0}) / 60 ))
  report "server health is fresh" "$([ "$age" -le 15 ] && echo 1 || echo 0)" "$age min old"
  while read -r state rest; do
    report "server: ${rest% (*}" "$([ "$state" = PASS ] && echo 1 || echo 0)" "$(sed -nE 's/.*\((.*)\)$/\1/p' <<<"$rest")"
  done < <(grep -E '^(PASS|FAIL) ' <<<"$status")
}
if [ -n "${HEALTH_URL:-}" ]; then server_check; fi

exit "$failed"
