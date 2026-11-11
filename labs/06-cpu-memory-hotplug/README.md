# Live CPU and Memory Hotplug

> [!WARNING]
> **Changes every VM on the cluster. Ask your environment owner first.**
> `just enable` switches the whole cluster to `LiveUpdate` by hand: a manual patch, not a product
> feature and not a supported configuration, so use it on a demo or test cluster only.
> `just restore` reverts it, and so does the next `kubev apply` (the installer).

Switch on live CPU and memory changes, which Kubermatic Virtualization (KubeV) v1.3 ships switched
off, and give a running VM more vCPUs and memory without a reboot.

**In vSphere terms:** *CPU Hot Plug* and *Memory Hot Add*, the question that comes up in every VMware
replacement evaluation. Each change is a live migration (KubeV's vMotion) into a bigger pod.

**Glossary:** [vSphere terms and their KubeV names](../glossary.md).

**At a glance:** about 20 min | needs dashboard, CLI and cluster-admin (patches the cluster-wide
KubeVirt CR, the settings of KubeV's VM engine) | changes the cluster: yes, every VM

## Before You Start

- Tools: `kubectl`, `virtctl`, `jq`, `perl` and [`just`](https://github.com/casey/just), set up in
  [lab 00](../00-setup/README.md). Run `just` in this folder.
- Cluster: 2+ schedulable nodes, the storage class `kubev-vms` (Longhorn) with RWX disks
  (ReadWriteMany: two nodes can attach them at once), and a VPC subnet for the VM's NIC, by default
  `tenant-subnet-01` as in the [UI guide](../01-create-vms/README.md). The nodes pull the disk image
  from quay.io; the guest needs no internet access.
- No lab VM needed: `just create` makes its own, `hotplug-demo`.
- The commands use your `KUBECONFIG`; set `KUBEV_KUBECONFIG` to point these labs at another file.
  `just ui` also needs `KUBEV_DASHBOARD`, your dashboard URL. All variables: Reference, at the end.

## Steps

### 1. Check the Cluster

Run `just preflight`. You should see: `ok` on every check, then the current `vmRolloutStrategy` (when
KubeVirt applies a VM change): `Stage`, the KubeV default. Fix any `MISS` line first.

### 2. Switch the Cluster to LiveUpdate

Run `just enable`. You should see: `vmRolloutStrategy: Stage -> LiveUpdate`. VMs that are already
running get the hotplug headroom at their next restart.

### 3. Create the Demo VM and Look at It

Run `just create`. It builds `hotplug-demo` (1 socket x 2 cores = 2 vCPU, 4 GiB, Ubuntu 24.04, NIC on
the VPC subnet) and waits about 2 min for the disk import and the first boot. You should see: a status
line with 2 vCPU, 4Gi and the headroom (max 4 sockets, 16Gi), then the console login `root` / `root`.
The VM's page in the dashboard (**Virtual Machines > hotplug-demo**) shows the same, on its first node:

![VM page before: 2 vCPU, 4Gi on kubev-demo-env-wk-1](.assets/01-vm-before.jpg)

Its **Console** tab (VNC) and `just guest` show what the guest itself sees, with its boot id (new at
every boot): `guest: 2 vCPUs online (max 8) | 3.8 GiB memory | booted 22:20, boot id 07ffd8a6`.

### 4. Add CPU and Memory in the Dashboard

In a second terminal, start `just watch`: the VM, its headroom and the latest migrations, every 3 s.
Then open the VM's edit page: `just ui`, or **Edit** on the VM page. Under **CPU / Memory** set
**Sockets** 1 -> 2 and **Memory (GB)** 4 -> 8. Leave **Cores** and **Threads** alone: they need a restart.

![Edit page, CPU / Memory: Sockets 2, Memory 8 GB](.assets/02-edit-cpu-memory.jpg)

Click **Save changes**. You should see: "These changes need a restart". That dialog and the *Applies
after restart* badge are static in KubeV v1.3, so pick **Save without restarting**.

![Restart dialog with Save without restarting](.assets/03-restart-dialog.jpg)

CLI alternative: `just resize 2 8`, or one at a time `just cpu 2` / `just mem 8`.

### 5. Watch It Go Live

You should see, within about 30 s: a migration `Succeeded` in `just watch`, and on the VM page 4 vCPU
and 8Gi on the other node, with the same IP. Its **Events** tab lists `Migrated`.

![VM page after: 4 vCPU, 8Gi on kubev-demo-env-wk-2, same IP](.assets/04-vm-after.jpg)

### 6. Check Inside the Guest

Open the **Console** tab again. You should see: a new line, printed when the vCPUs and memory came
in, with the **same boot id** - no reboot. `just guest` prints the same line.

![VNC console: 2 -> 4 vCPUs and 3.8 -> 7.8 GiB, same boot id](.assets/05-console-after.jpg)

To look around yourself, log in as `root` / `root` (a demo credential) on the console, or over
SSH from a machine inside the VPC, and run `lscpu` or `free -h`.

## What Happened

1. KubeV v1.3 configures KubeVirt with `vmRolloutStrategy: Stage`, so a change waits for a restart.
   With `LiveUpdate`, which KubeVirt 1.7 supports, a VM boots with headroom instead: `maxSockets`
   (the most sockets it can grow to live) and `maxGuest` (the most memory it can grow to live), both
   4x its boot values and fixed until its next restart.
2. Your change raised `cpu.sockets` and `memory.guest` (the memory the guest sees). KubeVirt
   live-migrated the VM into a virt-launcher pod (the pod that runs the VM's QEMU process) sized for
   the new values and plugged the vCPUs (as new sockets) and the memory (virtio-mem, a virtual device
   that adds memory in blocks) in on the target. One save, one migration, in about 20-30 s.
3. The VM kept its IP, its disks and its boot time. The guest took the memory by itself and the
   vCPUs through a udev rule (a guest rule for new devices) from the demo VM's cloud-init.

| Change on a running VM                     | KubeV default (`Stage`)        | With `LiveUpdate`                                |
|--------------------------------------------|--------------------------------|--------------------------------------------------|
| More CPU sockets, up to 4x the boot value  | restart                        | **live**, in about 20-30 s                       |
| More memory, VM sized with `memory.guest`  | restart                        | **live**, in about 20-30 s                       |
| More memory, VM created in the dashboard   | restart                        | restart - its memory is a pod request            |
| Cores, threads, GPUs, any decrease         | restart                        | restart                                          |
| Any change on a VM that can't live-migrate | restart                        | CPU: **evicted**; memory: restart                |
| Hot-added vCPUs inside an Ubuntu guest     | -                              | offline until onlined (udev rule in the demo VM) |
| VMs already running at the switch          | -                              | one restart to get the headroom                  |
| Dashboard restart dialog (static in v1.3)  | "These changes need a restart" | the same; **Save without restarting** goes live  |
| Survives `kubev apply`                     | -                              | no                                               |

*restart* = KubeVirt stores the change, sets `RestartRequired` on the VM (a condition: saved, waits
for a restart) and applies it at the next restart. *evicted* = shut down and booted again, no
prompt. NIC hotplug is a separate topic and not covered here.

## Key Takeaways

- The headroom is 4x the boot size and fixed at boot: size the boot value with that in mind, as with
  vSphere hot-add.
- Every change is a live migration, so the cluster needs a second node with room for the bigger VM.
- Still a restart: cores, threads, GPUs and any decrease.
- A VM that can't live-migrate (single-node RWO disk, GPU, pod-network bridge without the migration
  annotation) is shut down and booted again on a socket change - no prompt, no `RestartRequired`.

## Clean Up

Run `just cleanup restore`. You should see `demo VM and its disk are gone` and `vmRolloutStrategy: Stage`.
`cleanup` deletes the demo VM with its disk; `restore` sets `vmRolloutStrategy` back to what `enable`
found (KubeV default: `Stage`). VMs that booted while `LiveUpdate` was on keep their `maxSockets` and
`maxGuest` until their next restart - harmless, KubeVirt only acts on them under `LiveUpdate`.

## If It Goes Wrong

| What you see                                   | What to do                                         |
|------------------------------------------------|----------------------------------------------------|
| `just ui` says `set KUBEV_DASHBOARD to ...`    | `export KUBEV_DASHBOARD=<your dashboard URL>`      |
| `just enable` fails with `Forbidden`           | you need cluster-admin: ask your environment owner |
| `RESTART REQUIRED`, `just status` says `Stage` | `just enable`, then `just restart` once            |
| `RESTART REQUIRED` with `LiveUpdate` on        | restart-only change (table above): `just restart`  |
| `RESTARTED`: the VM shut down and booted again | it can't live-migrate: check that first (below)    |

Before you resize any other VM, check that it can live-migrate - anything but `True` means a restart:

```bash
kubectl -n kubermatic-virtualization get vmi <name> -o jsonpath='{.status.conditions[?(@.type=="LiveMigratable")].status}'
```

Next: [lab 07, Expose a VM](../07-expose-a-vm/README.md).

<details>
<summary>Reference: recipes, variables, timings, self-test</summary>

### Recipes

| Recipe               | What it does                                              |
|----------------------|-----------------------------------------------------------|
| `preflight`          | check the cluster and your tools (list below)             |
| `status`             | rollout strategy, demo VMs with their headroom            |
| `enable` / `restore` | switch to `LiveUpdate` / put the saved value back         |
| `create`             | create the demo VM and wait for its first report          |
| `cpu N`              | set the running VM's sockets to N, follow it              |
| `mem N`              | set `memory.guest` to N GiB, same follow-up               |
| `resize N M`         | sockets and memory in one change, like one dashboard save |
| `ui`                 | open the VM's edit page in the dashboard                  |
| `guest`              | the guest's own last report line                          |
| `watch`              | `status` every 3 s, for a second terminal                 |
| `restart`            | restart the VM; needed once if it booted before `enable`  |
| `cleanup`            | delete the demo VM and its disk                           |
| `e2e`                | the whole lab as a self-test, then `cleanup` + `restore`  |

- `preflight` checks: kubeconfig has a context, cluster reachable, KubeVirt deployed, storage class
  `kubev-vms`, `kubev-vms` hands out RWX, the network, 2+ nodes to migrate between, and `virtctl`,
  `jq`, `perl`. Then it prints the current `vmRolloutStrategy`.
- `status` also shows `RestartRequired` and the last migrations.
- `enable` saves the previous value in `.state/` for `just restore`.
- `create` makes an RWX disk, 1 socket x 2 cores, `memory.guest` 4Gi and the CPU-online udev rule.
- `cpu`, `mem` and `resize` follow the change to LIVE / RESTART REQUIRED and end in one line:
  `LIVE after 26s`, `RESTART REQUIRED: <KubeVirt's reason>` or `RESTARTED` (evicted).
- `guest` shows vCPUs online, memory, boot time and boot id.
- Steps 1-3 in one go: `just preflight enable create`.

### Variables

| Variable           | Default                                         | What it sets                             |
|--------------------|-------------------------------------------------|------------------------------------------|
| `KUBEV_KUBECONFIG` | your `KUBECONFIG`, else `~/.kube/config`        | the kubeconfig the recipes use           |
| `KUBEV_NAMESPACE`  | `kubermatic-virtualization`                     | the demo VM's namespace                  |
| `HOTPLUG_VM`       | `hotplug-demo`                                  | the demo VM's name                       |
| `KUBEV_NETWORK`    | `kubermatic-virtualization-tenant-subnet-01-sn` | the subnet's NetworkAttachmentDefinition |
| `KUBEV_DASHBOARD`  | none: `just ui` needs it                        | your dashboard URL                       |

The storage class `kubev-vms` and the Ubuntu 24.04 image are fixed in the Justfile.

### Timings

- Steps 1-3 (`just preflight enable create`): about 3 min; `create` takes about 2 min of it,
  including the disk import.
- In the self-test each change took 20-30 s from patch to done, most of it the target pod starting.
- Clicked through on kubev-dc on 2026-10-26 (the screenshots in the steps): the save changed exactly
  two lines of the VM (`cpu.sockets` 1 -> 2, `memory.guest` 4Gi -> 8Gi), both were live after 29 s
  through one migration, and the guest went from 2 to 4 vCPUs and from 3.8 to 7.8 GiB with the same
  boot id and IP.

### Internals

- A VM qualifies when it can live-migrate (RWX disk, a migratable network binding, no GPU or host
  device), sets `cpu.sockets` explicitly and sizes memory with `memory.guest` (2Mi-aligned, no
  `resources.requests.memory`). [`hotplug-demo-vm.yaml`](hotplug-demo-vm.yaml) marks these lines
  with `hotplug:`. Its NIC is a bridge on a VPC subnet, wired as the dashboard's create form does
  it: live-migratable, same IP after each migration, and no warnings on the edit page.
- The guest kernel takes the new memory by itself. Ubuntu leaves hot-added vCPUs offline on KVM (its
  udev rule covers Hyper-V and Xen only), so the demo VM's cloud-init adds one rule:
  ```
  SUBSYSTEM=="cpu", ACTION=="add", TEST=="online", ATTR{online}=="0", ATTR{online}="1"
  ```
  Without it, the guest's report line says `hot-added but OFFLINE`.
- `virtctl ssh` can't reach into a VPC, so the demo VM reports by itself: whenever its vCPUs or
  memory change, it prints one line to its VNC and serial console, e.g.
  `guest: 4 vCPUs online (max 8) | 7.8 GiB memory | booted 22:20, boot id 07ffd8a6`.
  `just guest` reads the last one from the serial console log. The same boot id before and after
  means no reboot.
- Why a VM that can't live-migrate is evicted on a socket change: KubeVirt does not check
  migratability for CPU hotplug, and KubeV's `workloadUpdateMethods` (how KubeVirt rolls a change
  out to running VMs) include `Evict`.

### Self-Test

`just e2e` runs the whole lab against the cluster, on its own VM `hotplug-e2e`, and puts it back
afterwards, also when a step fails: the KubeV default first (a CPU change waits for a restart), then
`enable`, one restart, three live changes and the guest check, then `cleanup` + `restore`. It uses
the CLI recipes, and it refuses to start unless the cluster is at the KubeV default.

Run on kubev-dc, 2026-10-26: passed, 7 min including cleanup; passed again on 2026-10-27 in 4 min.
Phases 2 and 3 of the first run:

```
== 2. LiveUpdate on; the running VM restarts once and comes back with the headroom
hotplug-e2e on kubev-demo-env-wk-1: 4 vCPU (sockets 2 x cores 2, max sockets 8) | memory 4Gi (max 16Gi) | live-migratable: True
guest: 4 vCPUs online (max 16) | 3.8 GiB memory | booted 22:29, boot id fd8e2d76
== 3. live hotplug
hotplug-e2e: sockets -> 3
  +7s cpu=2 hotplug=True migration=Scheduling node=kubev-demo-env-wk-1
  +15s cpu=2 hotplug=True migration=Running node=kubev-demo-env-wk-1
  +25s cpu=3 hotplug=none migration=Succeeded node=kubev-demo-env-wk-2
LIVE after 25s: cpu is 3, same VMI, no restart
hotplug-e2e: memory.guest -> 8Gi
  +4s mem=4Gi hotplug=True migration=Pending node=kubev-demo-env-wk-2
  +9s mem=4Gi hotplug=True migration=Succeeded node=kubev-demo-env-wk-2
  +27s mem=8Gi hotplug=none migration=Succeeded node=kubev-demo-env-wk-1
LIVE after 27s: mem is 8Gi, same VMI, no restart
hotplug-e2e: sockets -> 4, memory.guest -> 12Gi
  +3s cpu=3 hotplug=True migration=Scheduling node=kubev-demo-env-wk-1
  +12s cpu=3 hotplug=True migration=Running node=kubev-demo-env-wk-1
  +29s cpu=4 hotplug=none migration=Succeeded node=kubev-demo-env-wk-2
LIVE after 29s: cpu is 4, same VMI, no restart
  +3s mem=12Gi hotplug=none migration=- node=kubev-demo-env-wk-2
LIVE after 3s: mem is 12Gi, same VMI, no restart
guest: 8 vCPUs online (max 16) | 11.8 GiB memory | booted 22:29, boot id fd8e2d76
== e2e passed in 6 min
```

Tested with KubeV v1.3.0, KubeVirt v1.7.4, CDI v1.65.0, Kubernetes v1.34.11, Kube-OVN v1.15.16,
Longhorn v1.10.2 and an Ubuntu 24.04 guest.

</details>
