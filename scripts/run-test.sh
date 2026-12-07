#!/usr/bin/env bash
# Usage: ./run-test.sh rollout|drain [jobs]
# Queues jobs, lets workers start them, then does a rolling restart or a node drain
# while jobs are in flight, and reports how many jobs were lost.
set -uo pipefail
NS=dawn-lab; ACTION=${1:-rollout}; N=${2:-12}
rc(){ kubectl -n "$NS" exec deploy/redis -- redis-cli "$@"; }
busy_pods(){ for p in $(kubectl -n "$NS" get pod -l app=queue-worker --field-selector=status.phase=Running -o name); do
  kubectl -n "$NS" exec "$p" -- test -f /tmp/busy 2>/dev/null && echo "$p"; done; }

rc DEL jobs started done owner seq >/dev/null
for i in $(seq 1 "$N"); do rc RPUSH jobs "job-$(printf %03d "$i")" >/dev/null; done
echo "Queued $N jobs. Waiting 15 s so workers are mid-job..."; sleep 15
echo "In flight now: $(( $(rc SCARD started) - $(rc SCARD done) )) jobs"

t0=$(date +%s); NODE=""
case "$ACTION" in
  rollout)
    kubectl -n "$NS" rollout restart deploy/queue-worker
    kubectl -n "$NS" rollout status deploy/queue-worker --timeout=900s ;;
  drain)
    RNODE=$(kubectl -n "$NS" get pod -l app=redis -o jsonpath='{.items[0].spec.nodeName}')
    NODE=$(kubectl -n "$NS" get pod -l app=queue-worker -o jsonpath='{range .items[*]}{.spec.nodeName}{"\n"}{end}' | grep -v -x "$RNODE" | sort | uniq -c | sort -rn | awk 'NR==1{print $2}')
    [ -z "$NODE" ] && { echo "No worker node without Redis on it; spread the pods first."; exit 1; }
    echo "Draining $NODE (Redis is on $RNODE and stays put)"
    kubectl drain "$NODE" --ignore-daemonsets --delete-emptydir-data --timeout=900s ;;
  *) echo "usage: $0 rollout|drain [jobs]"; exit 1 ;;
esac
t1=$(date +%s); echo "$ACTION finished in $((t1-t0)) s. Waiting for the queue to finish..."

for i in $(seq 1 90); do
  q=$(rc LLEN jobs); b=$(busy_pods | wc -l)
  [ "$q" = "0" ] && [ "$b" = "0" ] && break; sleep 5
done
[ -n "$NODE" ] && kubectl uncordon "$NODE" >/dev/null && echo "Uncordoned $NODE"

S=$(rc SCARD started); D=$(rc SCARD done); Q=$(rc LLEN jobs)
echo "================ RESULT ($ACTION) ================"
echo "queued: $N   started: $S   done: $D   still queued: $Q"
echo "LOST (started but never finished): $((S-D))"
[ $((S-D)) -gt 0 ] && echo "lost jobs: $(rc SDIFF started done | tr '\n' ' ')"
echo "never started: $((N-S-Q))"
echo "$ACTION time: $((t1-t0)) s"
kubectl -n "$NS" get pod -l app=queue-worker -o custom-columns='POD:.metadata.name,NODE:.spec.nodeName,RESTARTS:.status.containerStatuses[0].restartCount,LAST-EXIT:.status.containerStatuses[0].lastState.terminated.reason'
