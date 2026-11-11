#!/usr/bin/env bash
# Health gate for kubev-dc: run it before and after a demo or a change to the cluster. Read-only.
# Checks nodes, Longhorn instance managers (pod IP = kube-ovn IP), Longhorn volumes, VM states,
# the dashboard, vmRolloutStrategy=Stage and the KubeVirt phase.
# Usage: health-gate.sh [label]
set -uo pipefail
export KUBECONFIG=${KUBEV_KUBECONFIG:-${KUBECONFIG:-$HOME/.kube/config}}
DASH=${KUBEV_DASHBOARD:-http://kubev.dc.k8c.io:8080}
rc=0
fail() { echo "FAIL: $*"; rc=1; }

echo "== health gate ${1:-} $(date -u +%FT%TZ)"

notready=$(kubectl get nodes --no-headers | awk '$2 != "Ready" {print $1}')
[ -z "$notready" ] && echo "nodes: all Ready" || fail "nodes not Ready: $notready"

while read -r pod ip node; do
  [ -z "$pod" ] && continue
  ovn=$(kubectl get ips.kubeovn.io "$pod.longhorn-system" -o jsonpath='{.spec.v4IpAddress}' 2>/dev/null)
  im=$(kubectl -n longhorn-system get instancemanagers.longhorn.io "$pod" -o jsonpath='{.status.currentState}' 2>/dev/null)
  if [ "$ip" = "$ovn" ] && [ "$im" = running ]; then
    echo "longhorn IM $node: running, pod IP $ip = kube-ovn"
  else
    fail "longhorn IM $pod on $node: state=$im podIP=$ip kube-ovn=$ovn"
  fi
done < <(kubectl -n longhorn-system get pods -l longhorn.io/component=instance-manager \
  -o jsonpath='{range .items[*]}{.metadata.name} {.status.podIP} {.spec.nodeName}{"\n"}{end}')

robust=$(kubectl -n longhorn-system get volumes.longhorn.io -o jsonpath='{range .items[*]}{.status.state}/{.status.robustness}{"\n"}{end}' | sort | uniq -c | tr '\n' ' ')
echo "longhorn volumes: $robust(detached/unknown = disks of stopped VMs)"
echo "$robust" | grep -q faulted && fail "faulted Longhorn volume"

bad=$(kubectl get vm -A --no-headers 2>/dev/null | awk '$4 !~ /^(Running|Stopped)$/ {print $1"/"$2"="$4}')
[ -z "$bad" ] && echo "VMs: all Running or Stopped ($(kubectl get vm -A --no-headers | wc -l | tr -d ' '))" || fail "VMs not settled: $bad"

code=$(curl -s -m 10 -o /dev/null -w '%{http_code}' "$DASH/")
[ "$code" = 200 ] && echo "dashboard: 200" || fail "dashboard answered $code"

strategy=$(kubectl -n kubevirt get kubevirt kubevirt -o jsonpath='{.spec.configuration.vmRolloutStrategy}')
[ "$strategy" = Stage ] && echo "vmRolloutStrategy: Stage" || fail "vmRolloutStrategy=$strategy"

phase=$(kubectl -n kubevirt get kubevirt kubevirt -o jsonpath='{.status.phase}')
[ "$phase" = Deployed ] && echo "KubeVirt: Deployed" || fail "KubeVirt phase=$phase"

[ $rc = 0 ] && echo "GATE OK" || echo "GATE FAILED"
exit $rc
