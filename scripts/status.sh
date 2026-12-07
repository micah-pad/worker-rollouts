#!/usr/bin/env bash
# Live view: queue depth, job counters and worker pods. Ctrl+C to stop.
NS=dawn-lab
while true; do clear
  rc(){ kubectl -n "$NS" exec deploy/redis -- redis-cli "$@" 2>/dev/null; }
  echo "$(date +%T)  queued=$(rc LLEN jobs)  started=$(rc SCARD started)  done=$(rc SCARD done)"
  kubectl -n "$NS" get pods -o wide | cut -c1-120
  sleep 3; done
