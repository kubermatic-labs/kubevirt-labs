# Demo Setup - Bastion VM

A dedicated **bastion VM** (`tobi-demo-bastion`) on the demo cluster: reachable box with
`netbird`, `tailscale` and `docker`, demo state on a 50G `/data` disk (OS disk disposable).

Two things differ from a plain KubeVirt VM:

1. **Cloud-init lives in a Secret** - KubeVirt caps inline `cloudInitNoCloud.userData` at
   **2048 bytes**; this bootstrap is ~4.2 kB.
2. **Access is by IP**, not a `virtctl` tunnel. Intended path is the public IP
   `34.159.197.234`, but that KubeLB hop is broken (parked, below) - **use `just ssh-ts`**.

## Prerequisites

`kubectl` on `PATH` (`virtctl` only for the console fallback) and `demo.env` (gitignored)
with `KUBECONFIG_KUBEV` + `KUBECONFIG_ROUTING_CLUSTER`. The KubeLB recipes additionally need
`helm` and `helmfile` - see `kubelb-ccm/README.md`.

## Files

| File                                  | Purpose                                                                                |
|---------------------------------------|----------------------------------------------------------------------------------------|
| `justfile`                            | Demo helper wrapping `deploy.sh`                                                       |
| `bastion-vm.yaml`                     | KubeVirt `VirtualMachine` - dataVolumeTemplates, pinned ovn IP, cloud-init `secretRef` |
| `cloudinit/bastion-user-data.sh`      | Bootstrap - plain bash, shellcheck-able, no size limit                                 |
| `deploy.sh`                           | `cloudinit` / `apply` / `status` / `endpoints` / `destroy`                             |
| `demo.env`                            | kubeconfigs, IPs, SSH user (gitignored)                                                |
| `routing-cluster/bastion-svc-lb.yaml` | LoadBalancer + manual Endpoints on the KKP routing cluster                             |
| `tailscale-routing.local.md`          | Manual steps to make the VM a tailnet subnet router (gitignored)                       |
| `kubelb-ccm/`                         | KubeLB CCM release for this cluster - see `kubelb-ccm/README.md`                       |
| `../health-gate.sh`                   | Read-only cluster check before and after a demo - see [`../README.md`](../README.md)   |

## Deploy

```bash
cd kubev-setup/demo-environment
just              # list recipes
just apply        # Secret -> VM -> wait Ready -> wire LB endpoints -> print SSH
just status       # VM state + pinned IP + public IP + endpoint health
just watch        # follow vm/vmi/po/pvc
```

## Connect

```bash
just ssh-ts                                       # WORKS TODAY - Tailscale, ubuntu@100.96.207.39
ssh ubuntu@tobi-demo-bastion.tailbf56ad.ts.net    # MagicDNS
just ssh                                          # public IP 34.159.197.234 - currently broken
just ssh-jump                                     # socat jump pod in the seed - no tailnet needed
just console                                      # serial console, last resort
```

> The key `id_rsa_loodse` lives **only in your ssh-agent**, not on disk. `BASTION_SSH_KEY`
> in `demo.env` is deliberately empty so no `-i` is passed. Set it only to force a key file.

> **virtctl must match the server** (KubeVirt **v1.6.5**); a newer brew `virtctl` breaks the
> console tunnel.

## Cloud-init is a Secret

```
cloudinit/bastion-user-data.sh
   │  just cloudinit   (kubectl create secret generic --from-file=userData=...)
   ▼
secret/tobi-demo-bastion-cloudinit  (key: userData)
   │  bastion-vm.yaml: cloudInitNoCloud.secretRef.name
   ▼
tobi-demo-bastion /dev/vdc  (NoCloud datasource)
```

> **YAML gotcha**: the Go field is `UserDataSecretRef` but the **YAML key is `secretRef`**.

Cloud-init user-data runs **per-instance**, so a reboot does *not* re-run it. After editing:

```bash
just cloudinit && just recreate    # fresh instance -> cloud-init runs again
```

Key rotation needs no recreate - the public key is inline in the bootstrap (marked
`ROTATE HERE`), or append over an open session:

```bash
just ssh-ts 'cat >> ~/.ssh/authorized_keys' < ~/.ssh/new_key.pub
```

## Why the VM IP is pinned

`svc/bastion-vm` on the routing cluster is **selector-less** (the VM is not a pod there) and
paired with a hand-written `Endpoints` object that hard-codes the address - an
auto-allocated IP would go stale on every recreate and SSH would break silently. So:

```yaml
ovn.kubernetes.io/ip_address: 172.16.15.255
```

Kyverno (`enforce-vm-vpc-namespace-slice`) freezes `logical_router` / `logical_switch` after
creation but not `ip_address`, so this is allowed; kube-ovn's `--keep-vm-ip=true` also
survives reboots and live migration. If it ever drifts, `just publish` re-patches the
Endpoints and warns you.

## Parked: KubeLB's public path is broken for the WHOLE routing cluster

> **Parked 2026-08-31.** Recorded in-cluster as annotations on `svc/bastion-vm`
> (`demo.k8c.io/known-issue`, `-status`, `-workaround`). Use Tailscale meanwhile.

`ssh ubuntu@34.159.197.234` -> `kex_exchange_identification: read: Connection reset by peer`.

**Not a NetworkPolicy and not the selector-less Endpoints.** Ruled out on both clusters:
no `NetworkPolicy` anywhere, no Calico `GlobalNetworkPolicy`/`HostEndpoint`, no kube-ovn
security groups or subnet ACLs (`ovn-default` is `private: false`).

The decisive test was a **control service** - plain nginx Pod, normal selector-based
LoadBalancer, same namespace:

| Backend                         | in-cluster                  | via KubeLB public IP |
|---------------------------------|-----------------------------|----------------------|
| `bastion-vm` (manual Endpoints) | `172.16.15.255:22` open     | RST at kex           |
| `kubelb-probe` (real nginx pod) | clusterIP + nodePort -> 200 | RST, 0 bytes, 0.02s  |

Both are healthy from inside and both die at the KubeLB edge, so the fault is KubeLB's data
path into this cluster. TCP accepted then RST with zero bytes in ~20 ms is an L4 proxy
failing its *upstream* connect: KubeLB routes to the tenant's `nodeIP:nodePort`, and this
tenant's only node `tobi-demo-router` is at **172.16.16.7** - a private kube-ovn address a
KubeLB envoy in the GCP fog cluster cannot route to.

Confirming needs the KubeLB management ("fog") cluster; its kubeconfig is not on this
machine.

> **Update 2026-09-03.** There is a second, closer break in the same chain. The
> `kubevirt-ccm` mirror of `bastion-vm` on *this* cluster -
> `svc/acbd7ec2eff89440a9e1a044469217e2` in `kubermatic-virtualization`, labelled
> `cluster.x-k8s.io/cluster-name: khf59tv58t` - is itself `<pending>`, because this cluster
> had no LoadBalancer implementation at all. `kubelb-ccm/` is the fix for that hop. The
> manager here is the KKP demo KubeLB (`kubelb.kkp.demo.kubermatic.io`), not fog.

## KubeLB CCM

`kubelb-ccm/` registers this cluster as tenant `kubev-vm-ccm` against the KubeLB manager
behind `kubelb.kkp.demo.kubermatic.io`, so a Service here can get a real public IP instead
of a `<pending>` LoadBalancer.

```bash
just kubelb-diff      # render only, no cluster writes
just kubelb-apply     # CRDs + secret/kubelb-cluster + helm upgrade --install
just kubelb-status    # CCM pod + which Services opted in
just kubelb-tenant    # manager-side: TenantState, LoadBalancers, Routes, Addresses
```

Scope is **opt-in**: only Services with `spec.loadBalancerClass: kubelb` are published, so
the 17 LoadBalancers already sitting `<pending>` on this cluster are left alone. That field
is immutable, so opting an existing Service in means recreating it.

**Verified 2026-09-03.** The manager's envoy does reach the nodes at `10.32.0.0/24`:
`svc/win10-demo` publishes on `34.159.77.166` and answers a real RDP handshake. The catch is
one layer down - a VM in its own kube-ovn VPC is unreachable over `nodeIP:nodePort`, so this
only works for VMs on `ovn-default`. Details in `kubelb-ccm/README.md`.

## TODO: workers hit DiskPressure and take the KDP control plane with them

> **Open, environment-specific - not a product bug.** First seen 2026-09-03 on
> `kubev-demo-env-wk-2`; recurred since (`DiskPressure` last cleared on wk-1 2026-09-11,
> on wk-2 2026-09-13). Quiet as of 2026-09-16. Nothing applied yet.
>
> The fix belongs in `kubermatic/demo-envs`, which we only have read access to. Filed there as
> [kubermatic/demo-envs#250](https://github.com/kubermatic/demo-envs/issues/250); local copy in
> [`issues/kubev-longhorn-storage-stability.md`](issues/kubev-longhorn-storage-stability.md).

When a worker crosses the kubelet eviction threshold the damage is not contained to whatever
filled the disk. The 2026-09-03 episode evicted `kube-multus-ds`, restarted the `kubev-*`
control-plane pods, and took the KDP-managed kube-ovn objects with them: both tenant VPCs,
their subnets and both `VpcEgressGateway`s were gone, KDP VMs were shut down, and
`win10-demo` was left paused on `IOerror ... volume: rootdisk`. The objects exist again
(recreated 2026-09-04), but a demo running at that moment is simply lost.

**Why a full Longhorn evicts unrelated pods.** `/var/lib/longhorn` sits on the *same
filesystem* as kubelet's ephemeral-storage, so Longhorn filling up is indistinguishable from
the node filling up and kubelet starts evicting by QoS and priority. That is how one VM disk
ends up killing multus and the KDP control plane.

**The fill-up itself is structural over-subscription, not a leak.** Longhorn is deliberately
over-provisioned - it was raised on 2026-08-04 to stop the 3-replica default from deadlocking
CDI imports on a 2-node cluster - and that same setting lets sparse volumes grow past what the
disks hold:

| Setting                                 | Value |
| --------------------------------------- | ----- |
| `storage-over-provisioning-percentage`  | 200   |
| `default-replica-count`                 | 3     |
| `replica-soft-anti-affinity`            | true  |
| `storage-minimal-available-percentage`  | 25    |
| kubelet `evictionHard nodefs.available` | 10%   |

3 replicas with soft anti-affinity on 2 workers means two replicas share a node, so 290G of
provisioned volumes already schedules 560G onto wk-1's 468G disk:

| Node | nodefs capacity | Longhorn scheduled | Actually used 2026-09-16 |
| ---- | --------------- | ------------------ | ------------------------ |
| wk-1 | 468.0G          | 560.1G (120%)      | 238.5G (51.0%)           |
| wk-2 | 468.0G          | 311.4G (67%)       | 180.0G (38.5%)           |

Longhorn stops scheduling *new* replicas at 25% free, but nothing stops *existing* sparse
volumes from filling the gap between there and kubelet's 10% hard eviction. That window is
the whole problem.

**The replica count is pinned in three places.** Changing only the global setting does nothing
for VM disks, because they all come from the `kubev-vms` StorageClass:

| Where                     | Field                         | Value       |
| ------------------------- | ----------------------------- | ----------- |
| global Longhorn setting   | `default-replica-count`       | 3           |
| `kubev-vms` StorageClass  | `parameters.numberOfReplicas` | 3           |
| existing volumes          | `spec.numberOfReplicas`       | 3 (all 9)   |

**Options, none chosen yet:**

- **Set replicas to 2 in all three places above.** On 2 nodes, 2 copies is strictly better
  than 3 copies for both availability and space - 3 copies just means two pile onto one node.
  Frees roughly a third of the scheduled capacity.
- **Give Longhorn its own filesystem** so it can never trigger kubelet eviction of unrelated
  pods. This fixes the blast radius rather than the fill rate, and is what stops a storage
  problem from deleting tenant VPCs.
- Add a third worker - removes the anti-affinity packing, and is the only option that also
  addresses the CDI-import deadlock the over-provisioning was working around.
- Raise `storage-minimal-available-percentage` clear of the kubelet threshold (35-40%) so
  Longhorn stops scheduling well before kubelet starts evicting.

Related: a host-assisted CDI clone needs **2x** the disk (a `tmp-pvc-<uid>` populator PVC
*plus* the target), so a 50G clone wants 100G nominal = 300G scheduled at 3 replicas. Those
orphaned `tmp-pvc-<uid>` PVCs have no ownerReferences and are never garbage-collected - check
for them first when space disappears.

## Changes to the shared cluster

Made by hand on kubev-dc, newest first. Check the current state before repeating one.

| Date       | Change                                      | Details                                                                                                                                                                                                                                                                                                                                                           |
|------------|---------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 2026-10-28 | KubeVirt feature gate `ExpandDisks` on      | Alpha in KubeVirt v1.7: a grown disk reaches the running guest ~10 s after the PVC resize, no restart (lab 03). Set live by a JSON patch of `kubevirt/kubevirt`, installer not re-run; no KubeVirt pod restarted, all 12 running VMs kept their launcher pod. Rollback and the installer caveat: below this table                                                 |
| 2026-10-28 | Grafana login = the dashboard's             | Anonymous access off. Grafana's admin comes from Secret `monitoring/grafana-admin`, a copy of the dashboard's `kubermatic-virtualization/kubev-basic-auth` made by `make auth` in `kubev/monitoring/` of `kubermatic/demo-envs`; after a dashboard password change run it again, it restarts Grafana                                                              |
| 2026-10-28 | Grafana on port 3000                        | <http://kubev.dc.k8c.io:3000/>: LoadBalancer Service `monitoring/grafana-lb` on the dashboard's MetalLB IP 10.32.0.6, which takes the sharing key `metallb.io/allow-shared-ip: kubev-dc` on both it and the dashboard Service `kubermatic-virtualization/dashboard`. `make expose` in `kubev/monitoring/` of `kubermatic/demo-envs`; `make remove` takes both off |
| 2026-10-28 | `demo-vm` Service and Ingress deleted       | `kubermatic-virtualization/demo-vm` and `demo-vm-ingress`, left over from a run of lab 07's manifests on 2026-07-06: no endpoints, and the Ingress class `nginx` does not exist here                                                                                                                                                                              |
| 2026-10-27 | Logs, node metrics, more dashboards         | Loki and Alloy in namespace `logging` (10Gi Longhorn PVC, 7 days: pod logs, VM serial consoles, events), node-exporter on every node, scrapes of Kube-OVN and Longhorn, 11 Grafana dashboards in 5 folders and the alert rule `KubeVirtVMNotReady`; `make all` in `kubev/monitoring/` of `kubermatic/demo-envs`                                                   |
| 2026-10-27 | Grafana with KubeVirt's dashboards          | Grafana in the same release in `monitoring`, no PVC, sidecar RBAC limited to that namespace; dashboards Top Consumers and Control Plane from kubevirt/monitoring. `make grafana` in `kubev/monitoring/` of `kubermatic/demo-envs` opens it on localhost:3000, read-only without a login                                                                           |
| 2026-10-27 | `health-gate.sh`                            | read-only: nodes, Longhorn instance managers (pod IP = kube-ovn IP), volumes, all VMs `Running` or `Stopped`, dashboard 200, `vmRolloutStrategy: Stage`, KubeVirt `Deployed`. Run it before `just break` of `labs/04-troubleshooting/` - its broken VMs fail the gate                                                                                             |
| 2026-10-26 | Monitoring for the dashboard                | kube-prometheus-stack in namespace `monitoring` (10Gi Longhorn PVC) wired into the dashboard, from `kubev/monitoring/` in `kubermatic/demo-envs`; ends "Prometheus is not available" on the VM Monitoring tab                                                                                                                                                     |
| 2026-10-26 | golden PVC `windows-10-golden` rebound      | the PVC was deleted on 2026-10-12, its PV `pvc-ef62e1ed-b03f-4211-a84a-84e642bbeba3` kept (`Retain`, `Released`): `claimRef` removed, PVC recreated with `volumeName` (RWX, Block, 50Gi, `kubev-vms`). Clone source of the dashboard image `win-10-golden` and of KDP's `WindowsVirtualMachine` - do not delete                                                   |
| 2026-10-25 | Longhorn instance manager on wk-1 recreated | its pod IP had drifted from the kube-ovn IP since the outage on 2026-10-20, so no volume attached on wk-1. Runbook: [kubermatic/demo-envs#263](https://github.com/kubermatic/demo-envs/pull/263)                                                                                                                                                                  |

Rollback of `ExpandDisks` (entry 11 of the list; the `test` op refuses if the order changed):

```sh
kubectl -n kubevirt patch kubevirt kubevirt --type json -p '[{"op":"test","path":"/spec/configuration/developerConfiguration/featureGates/11","value":"ExpandDisks"},{"op":"remove","path":"/spec/configuration/developerConfiguration/featureGates/11"}]'
```

`kubermatic-virtualization apply` rebuilds the gate list from its 4 defaults plus
`kubevirt.developerConfiguration.featureGates` of the KubeV config: list `ExpandDisks` there, and
the CR's 6 other non-default gates, or the next run drops them. kubev-dc's config file is not in
this repo or in `kubermatic/demo-envs`.

## Manual, NOT provisioned

Both survive only until the next `just recreate`.

**Mesh clients (skip-auth).** Cloud-init installs `netbird` + `tailscale` but runs neither
`up` - each needs an interactive browser/SSO login. Tailscale is currently logged in
(`100.96.207.39`); NetBird is installed but `NeedsLogin`.

```bash
sudo tailscale up      # prints a login URL
netbird up             # browser/device auth flow
```

**Demo user `nico`** - exists on the running VM (sudo + docker + password login), but no
user, password or hash lives in this repo. Cloud-init sets `PasswordAuthentication no`
globally, so re-add by hand:

```bash
sudo useradd -m -s /bin/bash -G sudo,docker nico
sudo passwd nico

# password login for nico ONLY - the box stays key-only for everyone else.
# `Match all` is load-bearing: this drop-in is included near the TOP of sshd_config,
# so without it the Match block stays open and scopes every later global directive to nico.
sudo tee /etc/ssh/sshd_config.d/98-nico.conf >/dev/null <<'EOF'
Match User nico
    PasswordAuthentication yes
Match all
EOF
sudo sshd -t && sudo systemctl reload ssh

echo 'nico ALL=(ALL) NOPASSWD:ALL' | sudo EDITOR=tee visudo -f /etc/sudoers.d/nico
sudo chmod 0440 /etc/sudoers.d/nico    # visudo leaves 0640; sudo rejects that
```

Verify: `sudo sshd -T -C user=nico | grep passwordauth` -> `yes`, `-C user=ubuntu` -> `no`.

## Sanity checks

```bash
just status                    # pinned IP == live IP, LB IP present, endpoints match
just cloudinit-log             # proves the Secret was consumed
just ssh-ts 'df -h /data; lsblk; ip -br a'    # 50G mount, enp1s0 == 172.16.15.255
```

## Tear down

```bash
just destroy      # VM + PVCs + cloud-init Secret
```

Deliberately leaves `svc/bastion-vm` alone - deleting it releases the public IP and KubeLB
hands out a different one. After recreating, run `just publish` (or `just apply`).

## Notes

- Root disk 15G from `quay.io/kubermatic-virt-disks/ubuntu:24.04-amd64`; data disk 50G blank,
  ext4, mounted at `/data` by UUID. Both on storage class `kubev-vms`.
- Data disk needs `source: { blank: {} }` - a source-less DataVolume stays Pending.
- NIC is on the **default pod network** (`ovn-default`, `172.16.0.0/16`) via plain
  `ovn.kubernetes.io/logical_switch` + `ip_address` annotations and a `bridge` interface on
  `pod: {}` - no multus NAD.
- An earlier revision used a multus NAD (`kubermatic-virtualization-workload-a-sn`,
  `10.0.166.0/24`), but VMs on that isolated VPC subnet were **not** reachable from the
  cluster plane. Since KubeVirt/Kyverno forbid patching `ovn.kubernetes.io/logical_*` in
  place, the move to `ovn-default` used `kubectl delete vm --cascade=orphan` so the PVCs
  survived and were re-referenced.
- The bastion answers on a **public** IP, so cloud-init disables password and
  keyboard-interactive auth. Key-only.
- `v1 Endpoints` is deprecated in k8s 1.33+ (routing cluster is 1.34) but still honoured. If
  you migrate to a hand-written `discovery.k8s.io/v1` EndpointSlice, delete the `Endpoints`
  object in the same change - running both invites the EndpointSliceMirroring controller to
  fight you.
