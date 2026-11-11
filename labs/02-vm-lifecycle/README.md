# VM Lifecycle

Start, stop, pause, restart and clone a VM on Kubermatic Virtualization (KubeV) v1.3, then trace
what the VM is made of in Kubernetes, down to the copies of its disk.

**In vSphere terms:** Power On, Shut Down Guest OS, Suspend, Restart Guest OS and Clone to Virtual
Machine. What Happened maps the .vmx, the ESXi host and the VMDK to their KubeV names.

**Glossary:** [vSphere terms and their KubeV names](../glossary.md).

**At a glance:** about 20 min | needs the dashboard and the CLI, no cluster-admin | changes the
cluster: yes, adds the clone `lab-ubuntu-2` and its disk until Clean Up

## Before You Start

- Tools: `kubectl`, `virtctl` (the KubeVirt CLI), `jq`, `perl` and
  [`just`](https://github.com/casey/just) (a command runner), set up in [lab 00](../00-setup/README.md).
  Run the `just` commands in this folder.
- `lab-ubuntu`, running, created in the dashboard: [Ubuntu VM guide](../01-create-vms/README.md).
- Optional: `lab-win10` from the [Windows VM guide](../01-create-vms/windows.md), for
  step 2's Windows column. Create it at least 20 min ahead; its disk clone takes about 16 min.
- The commands use your `KUBECONFIG`; set `KUBEV_KUBECONFIG` to point these labs at another file.
  The other variables are in the Reference at the end.

## Steps

### 1. Open the VM Page

In the dashboard, go to **Virtual Machines** and click `lab-ubuntu`.

You should see: a header with vCPU, memory, node, IP, instance type and OS, and the tabs Events,
Networking, Disks, Monitoring, Console and Backups. Note the node (the host it runs on) and the IP.
CLI: `just status` lists `lab-ubuntu` and its clones.

### 2. Pause, Stop, Start and Restart

On the VM page, click each action in turn and wait for its result:

| Click                  | You should see on `lab-ubuntu`              | On `lab-win10` (optional)  |
|------------------------|---------------------------------------------|----------------------------|
| **...** > **Pause**    | the VM pauses within seconds                | not measured yet           |
| **...** > **Resume**   | Running at once, without a reboot           | not measured yet           |
| **Stop**, then confirm | the guest shuts down in under 30 s          | up to an hour to shut down |
| **Start**              | Running in about 20 s, guest up in a minute | not measured separately    |
| **...** > **Restart**  | Running again in about 35 s                 | about 35 s, same IP        |

While paused, the header shows the node as "auto-select" and the IP as "-". After the restart,
compare the header with step 1: the node may have changed, the IP has not.
The dashboard has no force stop (a hard power-off). CLI:
`virtctl -n kubermatic-virtualization stop --force --grace-period 0 <vm>`

### 3. Clone the VM

KubeV v1.3 has no clone button. Clone from the CLI, then start the clone in the dashboard:
**Virtual Machines** > `lab-ubuntu-2` > **Start**.

```bash
just clone lab-ubuntu lab-ubuntu-2
```

You should see: `clone Succeeded` after about 10 s, and `lab-ubuntu-2` as a new, stopped VM with its
own disk `restore-<uid>-disk0`. Its first start takes about 1-3 min: go on with step 4 meanwhile.
CLI: `virtctl start -n kubermatic-virtualization lab-ubuntu-2`

### 4. See What the VM Is Made Of

```bash
just chain lab-ubuntu
```

You should see: one line per object, from the `VirtualMachine` down to the Longhorn `replicas` of
its disk, with status, node, IP and MAC. The Reference has a sample.

The dashboard shows the same objects: the VM page's **YAML** and **Instance YAML**,
**Storage > Data Volumes**, and the Events tab with the launcher pod's events.

### 5. Check the Clone

Open `lab-ubuntu-2` > **Console** > **Serial** and press Enter. You should see:
`lab-ubuntu-2 login:` - the clone boots under its own name.

## What Happened

`just chain` listed the Kubernetes objects behind the VM. In vSphere words:

| vSphere          | KubeV                                                 |
|------------------|-------------------------------------------------------|
| VM (.vmx)        | VirtualMachine, with `runStrategy`                    |
| powered-on VM    | VirtualMachineInstance + virt-launcher pod (QEMU/KVM) |
| ESXi host        | node                                                  |
| VMDK / datastore | DataVolume + PVC / StorageClass                       |
| vSAN copies      | Longhorn replicas                                     |
| port group       | Kube-OVN subnet (NetworkAttachmentDefinition)         |
| template         | golden image (dashboard: Images)                      |
| VMware Tools     | QEMU guest agent + VirtIO drivers                     |

1. Every button changes the **VirtualMachine**: the definition (CPU, memory, disks, NIC) plus a
   `runStrategy`, whether the VM should run. Stop sets `Halted` and sends an ACPI shutdown, the
   power-button signal (event *Signaled Graceful Shutdown*); Start sets `Always`.
2. A running VM adds a **VirtualMachineInstance** (VMI) and a **virt-launcher pod**, the pod that runs
   the VM's QEMU process, on one node. Stop removes both; the disks stay. Restart replaces both, so the
   VM may change node. The IP and MAC stay: Kube-OVN, the VM network, binds them to the VM name. Pause
   suspends the guest inside the same pod.
3. CDI, the disk importer, imports or clones each **DataVolume** into a **PVC** on the storage class
   `kubev-vms`, backed by a Longhorn volume with 2 replicas on different nodes.
4. `just clone` creates a **VirtualMachineClone** (a KubeVirt clone request): a snapshot of the
   source, its disk restored into a new PVC, and a new, stopped VM with its own MAC, firmware UUID and
   serial. The recipe then sets the hostname. The first start waits for Longhorn to restore the disk.
5. Windows gets up to an hour to shut down: the grace period of its bundled preference.

## Key Takeaways

- Every button is an API call on the VirtualMachine: the same works from `kubectl`, `virtctl` or Git.
- Stop is a guest shutdown, not a power cut; there is no Force Stop in the v1.3 dashboard.
- A restart may move the VM to another node; the IP and MAC stay.
- The clone gets its own MAC, firmware UUID and hostname; Windows clones come from a golden image.

## Clean Up

```bash
just cleanup lab-ubuntu-2
```

This deletes the clone, its restored disk and the VirtualMachineClone. Do not delete the clone in
the dashboard: its restored disk has no owner and stays behind. Keep `lab-ubuntu` for the next labs.

## If It Goes Wrong

| What you see                                 | What to do                                 |
|----------------------------------------------|--------------------------------------------|
| `just status` lists no VM                    | create `lab-ubuntu` or set `LAB_LINUX_VM`  |
| `VM lab-ubuntu-2 exists already`             | pick another name, or run Clean Up first   |
| `lab-win10` takes long to stop               | wait up to an hour, or force stop (step 2) |
| `just chain` shows `(not a Longhorn volume)` | ask for read access to `longhorn-system`   |

Next: [lab 03, Disks](../03-disks/README.md).

<details>
<summary>Reference: recipes, variables, timings, self-test</summary>

### Recipes

| Recipe                | What it does                                     |
|-----------------------|--------------------------------------------------|
| `clone source target` | clone a VM into a new, stopped VM                |
| `chain [vm]`          | the chain behind a VM (default `lab-ubuntu`)     |
| `status`              | the lab VM and its clones: status, node, IP      |
| `cleanup target`      | delete a clone made by `just clone` and its disk |
| `e2e`                 | self-test: clone, boot, check, chain, delete     |

- `clone` takes a running or a stopped source. The new VM gets its own disk, MAC and firmware UUID,
  and the new name in its cloud-init and the dashboard labels.
- `chain` walks VM -> VMI -> launcher pod -> DataVolume -> PVC -> PV -> Longhorn volume and replicas.
- `status` lists every VM whose name starts with `LAB_LINUX_VM` (default `lab-ubuntu`), so the clones
  show up too, with status, instance type, node and IP.
- `cleanup` also deletes the VirtualMachineClone. It refuses a VM that `just clone` did not make, and
  deletes only the disks the clone restored, never a shared one.

`just chain lab-ubuntu` on the test environment (your names, nodes and IPs differ):

```
VirtualMachine  lab-ubuntu                                     Running, runStrategy Always, instancetype u1.medium
  VMI           lab-ubuntu                                     Running on kubev-demo-env-wk-1, IP 10.166.10.8, MAC 6e:34:b6:f4:e0:52
  Pod           virt-launcher-lab-ubuntu-kzkj7                 the QEMU/KVM process of the VM, on kubev-demo-env-wk-1
  Volume        disk0                                          DataVolume lab-ubuntu-disk0 (Succeeded) -> PVC lab-ubuntu-disk0
    PVC         lab-ubuntu-disk0                               15Gi, ReadWriteMany, Block, class kubev-vms
    PV          pvc-937e8fe2-d6ac-41a0-8397-f94187d92f8a       Longhorn volume attached/healthy, attached to kubev-demo-env-wk-1
    replicas                                                   kubev-demo-env-wk-2 running, kubev-demo-env-wk-1 running
  Volume        cloudinitdisk                                  cloud-init (NoCloud), part of the VM spec
```

### Variables

| Variable           | Default                             | Used by                  |
|--------------------|-------------------------------------|--------------------------|
| `KUBEV_KUBECONFIG` | `KUBECONFIG`, else `~/.kube/config` | every recipe             |
| `KUBEV_NAMESPACE`  | `kubermatic-virtualization`         | every recipe             |
| `LAB_LINUX_VM`     | `lab-ubuntu`                        | `chain`, `status`, `e2e` |

### Measured Timings

Measured on an Ubuntu 24.04 and a Windows 10 VM.

| Action                 | Ubuntu (`lab-ubuntu`)                    | Windows 10 (`lab-win10`)                        |
|------------------------|------------------------------------------|-------------------------------------------------|
| Create (**Create VM**) | disk import from a registry, ~1-2 min    | clone of a 50 GB sysprep'd golden image: 16 min |
| Pause / Resume         | ~2 s, Resume instant, same boot          | not measured yet                                |
| Stop                   | ACPI shutdown, 24 s                      | ACPI shutdown, waits up to 3600 s               |
| Start                  | Running after 22 s, guest up after ~50 s | not measured separately                         |
| Restart                | 35 s, may change node, IP and MAC stay   | 34 s, guest agent back after 45 s, IP stays     |
| Clone (`just clone`)   | 6-11 s, clone's first start 54-180 s     | the golden image is the clone path              |
| Force stop             | no dashboard action, command below       | same                                            |

```bash
virtctl -n kubermatic-virtualization stop --force --grace-period 0 <vm>
```

### Internals

The bundled Windows preference also sets EFI with Secure Boot, SMM, the virtio disk bus and a 3600 s
grace period, so Windows gets up to an hour to shut down. The disk PVCs are RWX block on the storage
class `kubev-vms`.

KubeV v1.3 has no clone button. `just clone` applies a KubeVirt [`VirtualMachineClone`](vm-clone.yaml):

1. an online snapshot of the source (it works without a guest agent; the snapshot is then flagged
   `NoGuestAgent`),
2. the disk restored into a new PVC `restore-<uid>-<volume>`,
3. a new, stopped VM with a new MAC, firmware UUID and serial.

The clone filters out the two dashboard labels that carry the VM name
(`fw.kubevirt-manager.io/vm-name`, `kubevirt.io/domain`); the recipe sets them to the new name and
renames the `hostname:` line in the clone's cloud-init, so it boots under its own name. Its first
start is slower (54-180 s): Longhorn restores the disk from the snapshot.

The restored PVC has **no owner**: deleting the clone in the dashboard leaves the disk behind.
`just cleanup <clone>` deletes the VM, its restored disk and the VirtualMachineClone object.

### Self-Test

`just e2e` clones the Linux lab VM into `lab-ubuntu-e2e`, starts it, waits for `lab-ubuntu-e2e login:`
on its serial console, runs `chain` on it and deletes it again, also when a step fails. KubeVirt logs
every VM's serial console by default (the `guest-console-log` sidecar). On a cluster that turns this
off, `e2e` accepts the VMI's Ready condition instead and prints that the hostname is not checked:

```
lab-ubuntu-e2e is Ready after <n> s (no serial console log, so the hostname is not checked)
```

It gives up after 10 min. Last run on kubev-dc, the Kubermatic demo environment, 2026-10-27: passed in
3 min, 180 s from the clone to the login prompt (output trimmed).

```
== 1. clone lab-ubuntu -> lab-ubuntu-e2e
virtualmachineclone.clone.kubevirt.io/lab-ubuntu-e2e created
clone Succeeded after 6 s
lab-ubuntu-e2e: Stopped, disk restore-f94c0da2-31a1-4588-a279-68097376b25f-disk0, MAC from the cluster at first start
== 2. start the clone
VM lab-ubuntu-e2e was scheduled to start
  40 s: Starting
  76 s: Starting
  110 s: Starting
  146 s: Starting
lab-ubuntu-e2e boots with its own hostname after 180 s
== 3. chain
VirtualMachine  lab-ubuntu-e2e                                 Running, runStrategy Always, instancetype u1.medium
  VMI           lab-ubuntu-e2e                                 Running on kubev-demo-env-wk-1, IP 10.166.10.32, MAC 42:e1:55:4a:72:8d
  Volume        disk0                                          PVC restore-f94c0da2-31a1-4588-a279-68097376b25f-disk0
    PVC         restore-f94c0da2-31a1-4588-a279-68097376b25f-disk0 15Gi, ReadWriteMany, Block, class kubev-vms
    PV          pvc-b8e4958c-0f7d-4501-8f0f-1766d1fb9d02       Longhorn volume attached/healthy, attached to kubev-demo-env-wk-1
== cleanup
lab-ubuntu-e2e, its restored disk and the VirtualMachineClone are gone
```

Tested with KubeV v1.3.0, KubeVirt v1.7.4, CDI v1.65.0, Kubernetes v1.34.11, Kube-OVN v1.15.16,
Longhorn v1.10.2, an Ubuntu 24.04 and a Windows 10 Pro guest.

</details>
