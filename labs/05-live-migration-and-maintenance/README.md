# Live Migration, Host Maintenance and Host Failure

Live-migrate a Linux and a Windows VM, put a node into maintenance mode and simulate a host failure on
Kubermatic Virtualization (KubeV) v1.3, while a probe pings one VM and connects to the other's RDP port.

**In vSphere terms:** the three questions every VMware replacement gets. vMotion is **Migrate**,
maintenance mode is a node drain, and vSphere HA is KubeVirt restarting a crashed VM - for a lost host
only once the host is confirmed off.

**Glossary:** [vSphere terms and their KubeV names](../glossary.md).

**At a glance:** about 30 min | needs the dashboard, the CLI and cluster-admin rights (`just drain`
cordons and drains a node) | changes the cluster: yes, briefly - a node is cordoned (takes no new VMs)
until the recipe uncordons it; the lab VMs move between nodes. Shared environment? Ask its owner first.

## Before You Start

- `kubectl`, `virtctl`, `jq`, `perl`, `bash` and [`just`](https://github.com/casey/just), set up in
  [lab 00](../00-setup/README.md). Run every command in this folder.
- A KubeV cluster with two nodes that take VMs and can pull the probe image `nicolaka/netshoot:v0.13`.
- `lab-ubuntu` ([Ubuntu guide](../01-create-vms/README.md)) and `lab-win10`
  ([Windows guide](../01-create-vms/windows.md)), running, created in the dashboard: an RWX
  disk (two nodes can attach it at once) and the NIC on VPC `tenant-vpc-01`, subnet `tenant-subnet-01`.
- The commands use your `KUBECONFIG`; set `KUBEV_KUBECONFIG` to point these labs at another file. The
  other variables are in the Reference at the end.

## Steps

### 1. Check the VMs and Start the Probe

Run `just preflight probe-up`. `preflight` checks the cluster, its nodes, your tools and both VMs.
`probe-up` starts the pod `lab-probe` ([`probe-pod.yaml`](probe-pod.yaml)) on the VMs' subnet: it
pings `lab-ubuntu` every 0.2 s and opens a TCP connection to the RDP port of `lab-win10` every 0.5 s
(the Windows firewall drops ICMP, the protocol of ping).

You should see: an `ok` line for every check, then a line starting with `probe: ping lab-ubuntu`.

In a second terminal in this folder, run `just probe` and leave it running. You should see one line
every 5 s, the time in UTC (the pod's clock):

```
07:09:16  ping 23 ok   0 lost  |  rdp 10 ok  0 failed
07:09:21  ping 25 ok   0 lost  |  rdp 10 ok  0 failed
07:09:26  ping 24 ok   0 lost  |  rdp 10 ok  0 failed
```

Each line counts the pings answered and lost, and the RDP connects that worked or failed, since the
line before. A line with a lost ping or a failed connect ends in `<--`.

### 2. Live-Migrate the Windows VM

In the dashboard, open **Virtual Machines** > `lab-win10` > **...** > **Migrate**. This is vMotion.

You should see: no confirmation, only a toast *VM migration initiated*. After about 40 s the VM's
header shows the other node and the same IP, and the **Events** tab lists `Migrated`. The probe shows
at most one failed RDP connect.
CLI: `kubectl -n kubermatic-virtualization get vmim` lists the migration object.

### 3. Live-Migrate the Linux VM

Do the same for `lab-ubuntu`: **...** > **Migrate**.

You should see: the migration done in about 20 s, and 1-2 lost pings in the probe.
CLI: `just migrate lab-ubuntu` migrates it and prints the source and target node, how long the target
pod and the memory copy took, and what the probe lost.

### 4. Put a Node into Maintenance Mode

Run `just drain`. It cordons the node `lab-ubuntu` runs on (no new VMs start there), drains the
launcher pods (the pods that run the VMs' QEMU processes) of `lab-ubuntu` and `lab-win10` from it, and
uncordons the node again, also when the drain fails or you press Ctrl-C.

You should see: `node/<node> cordoned`, then *"Eviction triggered evacuation of VMI ..."* lines (VMI:
VirtualMachineInstance, a running VM): each eviction became a live migration. Within about 2 min,
`node/<node> uncordoned`, the output of `just status` (where each VM went) and a `probe:` line with
one or two lost pings.

### 5. Simulate a Host Failure

Run `just kill lab-ubuntu`. It force-deletes the virt-launcher pod of `lab-ubuntu`: the VM stops
without a shutdown, as if its host had lost power. `just kill` refuses any VM other than `lab-ubuntu`
and `lab-win10`.

You should see: a `force-deleting virt-launcher-lab-ubuntu-...` line, and within about a minute
`new VMI Running on <node> after <n> s`. In the probe, the line in which `lab-ubuntu` answers again
counts the missed pings as `lost` and ends in `<--`. About 25 s after the new VMI runs, the serial
console shows the login prompt.
CLI: `virtctl -n kubermatic-virtualization console lab-ubuntu` (leave it with `Ctrl+]`).

## What Happened

**Live migration:** KubeVirt started a second virt-launcher pod on the other node, copied the guest
memory while the VM ran, and switched over. The VM kept its IP and MAC (Kube-OVN, the cluster network,
binds them to the VM name) and its disks: RWX block volumes on Longhorn, which both nodes attach during
the switch. About 13 s of each migration is the target pod starting; the rest is the memory copy.

**Maintenance:** we found no cordon or drain action on the dashboard's **Nodes** page, so maintenance
runs through `kubectl`. KubeVirt's eviction webhook answers the eviction of a VM pod with *"Eviction
triggered evacuation of VMI ..."* and starts a live migration; `kubectl drain` retries until the source
pod is gone. This needs `evictionStrategy: LiveMigrate` (what a VM does when its node is drained), which
dashboard VMs get. A VM from YAML without the field gets `None` and is shut down, then started on
another node. A `LiveMigrate` VM that cannot migrate blocks the drain, so a full `kubectl drain` on a
shared cluster can hang on someone else's VM - hence `just drain` drains only the two lab VMs.

**Host failure:** with its QEMU process gone, KubeVirt reported *"The VirtualMachineInstance crashed"*.
The VM has `runStrategy: Always`, so it got a new VMI on a node with room. A real host outage is slower
on purpose: Kubernetes cannot tell a dead host from a cut-off one, and two copies of a VM writing the
same disk would corrupt it. So the VMs of a lost host start elsewhere only after the host is fenced
(confirmed off); the timeline is in the Reference.

## Key Takeaways

- A live migration needs room for a second copy of the VM on the target node for a few seconds.
- The Windows guest agent and the RDP port stay reachable through the switch; one TCP connect may fail.
- `kubectl drain <node>` is the maintenance mode. Check `evictionStrategy` on VMs created from YAML,
  or the drain shuts them down instead of moving them.
- vSphere HA restarts VMs after a host outage by itself, using host and datastore heartbeats. Here the
  same needs fencing: an operator step, or node remediation installed on top.

## Clean Up

Stop `just probe` with Ctrl-C, then run `just cleanup` to delete the probe pod. The lab VMs stay; they
may now run on other nodes than before. `just status` should show no node as `CORDONED`.

## If It Goes Wrong

| What you see                                     | What to do                                       |
|--------------------------------------------------|--------------------------------------------------|
| `MISS  cluster reachable`                        | Check `KUBECONFIG` / `KUBEV_KUBECONFIG`          |
| `MISS  lab-ubuntu running` (or `lab-win10`)      | Create it per its guide, with exactly that name  |
| `MISS` for `live-migratable`, `evictionStrategy` | Recreate the VM per its guide, in the dashboard  |
| `MISS  2+ uncordoned nodes ... (found 0)`        | Your user may lack rights: ask for cluster-admin |
| `just drain` hangs for minutes                   | Ctrl-C (the node gets uncordoned), `just status` |

Next: [lab 06, CPU and memory hotplug](../06-cpu-memory-hotplug/README.md).

<details>
<summary>Reference: recipes, variables, timings, self-test</summary>

### Recipes

Run `just` alone in this folder to list them.

| Recipe         | What it does                                 | Default                  |
|----------------|----------------------------------------------|--------------------------|
| `preflight`    | checks the cluster, both lab VMs, the tools  | -                        |
| `status`       | nodes, both lab VMs, their latest migrations | -                        |
| `probe-up`     | (re)creates the probe pod with current IPs   | -                        |
| `probe`        | live view: pings and RDP connects every 5 s  | -                        |
| `migrate [vm]` | `virtctl migrate`, follows and times it      | `lab-ubuntu`             |
| `drain [node]` | cordon, drain the lab VMs only, uncordon     | the node of `lab-ubuntu` |
| `kill vm`      | force-deletes a lab VM's launcher pod        | -                        |
| `cleanup`      | deletes the probe pod                        | -                        |
| `e2e`          | the whole story as a self-test               | -                        |

- `preflight`: the cluster answers; 2+ nodes take VMs (uncordoned, without a `NoSchedule` or
  `NoExecute` taint); `lab-ubuntu` and `lab-win10`, looked up by name, run, are live-migratable and
  have `evictionStrategy: LiveMigrate`; `virtctl`, `jq` and `perl` are installed. One `ok` or `MISS`
  line per check.
- `status`: the worker nodes that take VMs (cordoned or not); `lab-ubuntu` and `lab-win10`, looked up
  by name, with node, IP, live-migratable and eviction strategy; their four latest migrations.
- `migrate`: prints the source and target node, the target-pod time, the memory copy + switchover
  time, the migration mode and what the probe lost.
- `drain`: evicts nothing but the launcher pods of the two lab VMs, selected by name (`LAB_LINUX_VM`,
  `LAB_WINDOWS_VM`), and uncordons the node also when the drain fails or is interrupted. It runs:

  ```bash
  kubectl cordon <node>
  kubectl drain <node> --pod-selector='kubevirt.io=virt-launcher,vm.kubevirt.io/name in (lab-ubuntu,lab-win10)' \
    --delete-emptydir-data --ignore-daemonsets --timeout=8m
  kubectl uncordon <node>
  ```

- `kill`: refuses any VM that is not `lab-ubuntu` or `lab-win10`, and a VM whose `runStrategy` is not
  `Always` or `RerunOnFailure`. Then it runs `kubectl delete pod <launcher> --force --grace-period=0`
  and waits up to 5 min for the new VMI.

### Variables

| Variable           | Default                                         | Sets                         |
|--------------------|-------------------------------------------------|------------------------------|
| `KUBEV_KUBECONFIG` | `KUBECONFIG`, else `~/.kube/config`             | the cluster                  |
| `KUBEV_NAMESPACE`  | `kubermatic-virtualization`                     | namespace of VMs and probe   |
| `KUBEV_NETWORK`    | `kubermatic-virtualization-tenant-subnet-01-sn` | the probe's subnet (its NAD) |
| `LAB_LINUX_VM`     | `lab-ubuntu`                                    | the Linux lab VM             |
| `LAB_WINDOWS_VM`   | `lab-win10`                                     | the Windows lab VM           |

`KUBEV_NETWORK` is the NetworkAttachmentDefinition (NAD) of the VMs' subnet; KubeV gives a Kube-OVN
subnet and its NAD the same name.

### Measured Timings

Live migration:

| Phase                    | Ubuntu VM (4 GiB) | Windows 10 VM (8 GiB) |
|--------------------------|-------------------|-----------------------|
| target pod ready         | 12-14 s           | 13-14 s               |
| memory copy + switchover | 6-7 s             | 25-31 s               |
| probe                    | 1-2 pings lost    | 1 RDP connect lost    |

The other scenarios:

| Scenario                    | Ubuntu VM (4 GiB)                        | Windows 10 VM (8 GiB)              |
|-----------------------------|------------------------------------------|------------------------------------|
| host maintenance (drain)    | live-migrated, 1-2 pings lost            | live-migrated, no RDP connect lost |
| VM process dies (simulated) | Running after 22-64 s, login ~25 s later | not tested                         |
| host outage                 | not simulated on a shared cluster        | not simulated                      |

In the drain, the eviction webhook live-migrated both VMs.

### Internals

- **Live migration:** KubeVirt copies the memory with `PreCopy` (copy while the VM runs, then switch
  over), with `allowAutoConverge: true` on this cluster (throttles the guest's vCPUs so the copy can
  catch up). KubeVirt's defaults cap it at 5 parallel migrations per cluster and 2 outbound per node,
  with a completion timeout of 150 s per GiB and a progress timeout of 150 s.
- **Drain:** the eviction webhook is `virt-launcher-eviction-interceptor`, and the migrations it
  starts are named `kubevirt-evacuation-...`. `kubectl drain` retries every 5 s until the source pod
  is gone.
- **Nodes page:** we checked the node cards and the top of the node detail drawer in the KubeV v1.3
  dashboard, not the bottom of the drawer.

What a drain does, by `evictionStrategy`:

- `LiveMigrate`, what VMs created in the dashboard get: live-migrated.
- `None`, what VMs from YAML without the field get (the cluster default is unset): shut down (16 s in
  the test), then started on another node.
- `LiveMigrate` on a VM that cannot migrate (RWO disk, pod-network bridge): the drain blocks until
  someone moves or stops the VM. RWO disk: only one node at a time can attach it. Pod-network bridge:
  a NIC bridged to the pod network.

A real host outage, step by step:

1. After ~50 s: the node turns `NotReady`.
2. After 5 min: the launcher pods' 300 s tolerations for `not-ready` / `unreachable` run out. They are
   evicted, but stay `Terminating` - nobody can confirm the host is off.
3. After 5 min: the heartbeat of virt-handler (KubeVirt's agent on each node) is stale, and the node
   is marked unschedulable for VMs.
4. Until fenced: no replacement. KubeVirt fails a VMI only when its pod is gone and the heartbeat
   timed out.
5. Fenced: after the host is confirmed off, the taint
   `node.kubernetes.io/out-of-service=nodeshutdown:NoExecute` (Kubernetes non-graceful node shutdown,
   GA since v1.28) or a force-delete of the pods lets the VMs start elsewhere, as in the simulation.

Sources: Kubernetes defaults, the launcher pods' tolerations on this cluster, and the KubeVirt user
guide page [Unresponsive nodes](https://kubevirt.io/user-guide/cluster_admin/unresponsive_nodes/).
Fencing can be automated with node remediation, for example medik8s Node Health Check with Self Node
Remediation or Fence Agents Remediation - not installed and not tested here.

Tested with KubeV v1.3.0, KubeVirt v1.7.4, Kubernetes v1.34.11, Kube-OVN v1.15.16, Longhorn v1.10.2,
an Ubuntu 24.04 and a Windows 10 Pro guest.

### Self-Test

`just e2e` runs preflight, starts the probe, migrates both VMs, drains the node of the Linux VM and
kills the Linux VM once. A probe that ran before the test stays. Last run on kubev-dc, 2026-10-27:
passed in 3 min (the drain's repeated retry lines trimmed). The drain also removed two older
`lab-win10` launcher pods that were still on the node after its migration.

```
== 1. live migration lab-ubuntu
VM lab-ubuntu was scheduled to migrate
lab-ubuntu: Succeeded, kubev-demo-env-wk-1 -> kubev-demo-env-wk-2 | target pod ready after 14 s, memory copy + switchover 7 s | mode PreCopy
probe: 1 pings lost (0.2 s), 0 RDP connects failed (0.0 s)
== 2. live migration lab-win10
VM lab-win10 was scheduled to migrate
lab-win10: Succeeded, kubev-demo-env-wk-2 -> kubev-demo-env-wk-1 | target pod ready after 13 s, memory copy + switchover 31 s | mode PreCopy
probe: 0 pings lost (0.0 s), 1 RDP connects failed (0.5 s)
== 3. scoped drain
lab VMs on kubev-demo-env-wk-2: lab-ubuntu
node/kubev-demo-env-wk-2 cordoned
node/kubev-demo-env-wk-2 already cordoned
evicting pod kubermatic-virtualization/virt-launcher-lab-win10-pwthq
evicting pod kubermatic-virtualization/virt-launcher-lab-ubuntu-5vw4r
evicting pod kubermatic-virtualization/virt-launcher-lab-win10-8jvks
pod/virt-launcher-lab-win10-8jvks evicted
pod/virt-launcher-lab-win10-pwthq evicted
pod/virt-launcher-lab-ubuntu-5vw4r evicted
node/kubev-demo-env-wk-2 drained
node/kubev-demo-env-wk-2 uncordoned
drain finished after 33 s (exit 0)
node kubev-demo-env-wk-1: schedulable
node kubev-demo-env-wk-2: schedulable
lab-ubuntu: Running on kubev-demo-env-wk-1, ip 10.166.10.8 | live-migratable True | eviction LiveMigrate
lab-win10: Running on kubev-demo-env-wk-1, ip 10.166.10.9 | live-migratable True | eviction LiveMigrate
migration kubevirt-evacuation-6lkk6: Succeeded kubev-demo-env-wk-1 -> kubev-demo-env-wk-2
migration kubevirt-migrate-vm-tkb9m: Succeeded kubev-demo-env-wk-1 -> kubev-demo-env-wk-2
migration kubevirt-migrate-vm-x5tqm: Succeeded kubev-demo-env-wk-2 -> kubev-demo-env-wk-1
migration kubevirt-evacuation-c24l9: Succeeded kubev-demo-env-wk-2 -> kubev-demo-env-wk-1
probe: 2 pings lost (0.4 s), 0 RDP connects failed (0.0 s)
== 4. simulated host failure
18:09:11 force-deleting virt-launcher-lab-ubuntu-fcpkd on kubev-demo-env-wk-1 - no shutdown, like a host losing power
pod "virt-launcher-lab-ubuntu-fcpkd" force deleted from kubermatic-virtualization namespace
18:10:15 new VMI Running on kubev-demo-env-wk-1 after 64 s, the guest boots now (login prompt ~25 s later)
== e2e passed in 3 min
```

</details>
