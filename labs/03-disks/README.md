# Disk Operations

Grow a VM disk, add a blank one, and hot-plug and unplug it on a running VM in the Kubermatic
Virtualization (KubeV) v1.3 dashboard.

**In vSphere terms:** "Extend a VMDK" and "Add a hard disk". On KubeV, adding and removing a disk
is live. A grown disk reaches the guest after a VM restart, or right away when KubeVirt's alpha
`ExpandDisks` feature gate is on.

**Glossary:** [vSphere terms and their KubeV names](../glossary.md).

**At a glance:** about 20 min | needs: dashboard, CLI optional | changes the cluster: no, but your
lab VMs' disks stay grown

## Before You Start

- `lab-ubuntu`, running, from the [Ubuntu VM guide](../01-create-vms/README.md). For the optional
  Windows step: `lab-win10` from the [Windows VM guide](../01-create-vms/windows.md).
- The storage class `kubev-vms`: Longhorn (KubeV's storage system), RWX block (shared raw disks).
- A shell in the Ubuntu guest for `lsblk`: VM page > **Console** > Serial, or
  `virtctl -n kubermatic-virtualization console lab-ubuntu`
  (login: [Access the VM](../01-create-vms/README.md#access-the-vm)).
- Optional, for the CLI checks: `kubectl` ([lab 00](../00-setup/README.md)). It uses your
  `KUBECONFIG`; the lab VMs live in the namespace `kubermatic-virtualization` (a namespace groups
  Kubernetes objects, like a folder).

## Steps

### 1. Grow the Disk

Open Storage > **Data Volumes**. Each row is a DataVolume: a VM disk, backed by a PVC
(PersistentVolumeClaim, the Kubernetes request for storage). In the row of `lab-ubuntu-disk0`, the
disk of `lab-ubuntu`, open the row menu (**...**) > **Resize**. The dialog pre-fills the current
size as raw bytes in a field labelled GB: clear it and type the new size in GB, e.g. 20.

You should see: the new size in the Data Volumes list within seconds.
CLI: `kubectl -n kubermatic-virtualization get pvc lab-ubuntu-disk0` - its CAPACITY grows at once.

### 2. Check What the Guest Sees

In the `lab-ubuntu` console, run `lsblk`. What you see depends on KubeVirt's `ExpandDisks` feature
gate (a switch for an optional feature, [why](#what-happened)):

| `ExpandDisks`                                       | You should see                                                               | Next                                                     |
|-----------------------------------------------------|------------------------------------------------------------------------------|----------------------------------------------------------|
| off: the KubeV v1.3 default                         | the boot disk `vda` still at the old size: the running guest has not grown   | [step 3a](#3a-gate-off-restart-the-vm)                   |
| on: alpha, on the demo environment since 2026-10-28 | `vda` at the new size about 10 s after the resize; `/` still at the old size | [step 3b](#3b-gate-on-grow-the-partition-and-filesystem) |

CLI: `kubectl -n kubermatic-virtualization get events --field-selector reason=VolumeResizeSuccessful`
shows that the storage side has finished.

### 3a. Gate Off: Restart the VM

On the VM page, click **...** > **Restart**; the VM is back in about 35 s. Log in again and run
`lsblk` and `df -h /`. You should see: `vda` at the new size and the root filesystem `/` grown
into it. Ubuntu's cloud-init (the boot-time setup tool in the image) grows `/` at boot: nothing to
do in the guest.

### 3b. Gate On: Grow the Partition and Filesystem

The disk has grown, its root partition `vda1` and the filesystem on it have not. In the guest:

```bash
sudo growpart /dev/vda 1 && sudo resize2fs /dev/vda1
df -h /
```

You should see: `CHANGED: partition=1 ...`, an online resize by `resize2fs`, then `/` at the new
size (14G -> 15G after growing the disk by 1 GiB in the test), with no restart. A restart as in
step 3a works too: cloud-init grows `/` at boot.

### 4. Optional: Grow the Windows Disk

Resize `lab-win10-disk0`, the disk of `lab-win10`, as in step 1 (the test went from 55 to 60 GB)
and restart the VM. With `ExpandDisks` on, the live path was tested on Ubuntu only.
Windows sees the bigger disk, but C: keeps its size. The golden image (the Windows template disk
the VM is cloned from) puts C: last, after WinRE, EFI and MSR, so in the guest Disk Management >
**Extend Volume** grows it, or PowerShell:

```powershell
Resize-Partition -DriveLetter C -Size (Get-PartitionSupportedSize -DriveLetter C).SizeMax
```

You should see: C: grows into the new space (46.3 -> 59.1 GB in the test). A VM created from the
golden image starts with C: at 46.3 GB even on a 55 GB disk: extend it once after creating the VM.

### 5. Create a Blank Disk

Storage > Data Volumes > **New Disk**: name `lab-ubuntu-data`, 5 GB. The storage class defaults
to `longhorn`: pick `kubev-vms`, like the VM disks (both classes work).

You should see: `lab-ubuntu-data` Bound (its storage is ready) after about 10 s.

### 6. Hot-Plug the Disk Into the Running VM

On the `lab-ubuntu` VM page, open **Disks** > **Hotplug Volume**. Pick `lab-ubuntu-data`, Type
**Disk** (or LUN); the dialog also offers Cache and Read Only. The picker lists every DataVolume
in the namespace, boot disks of running VMs too: pick only a disk you created, because two VMs
writing one disk corrupt it.

You should see: a new `sda` (5G, SCSI bus) in `lsblk` about 11 s later, with no restart.
CLI: `kubectl -n kubermatic-virtualization get vmi lab-ubuntu -o jsonpath='{.status.volumeStatus}'`
shows its hotplug phase (VMI: the running instance of the VM).

### 7. Unplug the Disk

On the VM page, **Disks** > row menu of `lab-ubuntu-data` > **Unplug**, then confirm. You should
see: `sda` gone from `lsblk` at once; the DataVolume stays for the next hot-plug.
CLI: `kubectl -n kubermatic-virtualization get vm lab-ubuntu -o jsonpath='{.spec.template.spec.volumes}'`
lists a hot-plugged disk in the VM spec (its stored definition); after the unplug it is gone.

## What Happened

| Operation                      | Live?                    | Guest sees it                             |
|--------------------------------|--------------------------|-------------------------------------------|
| Grow a disk, `ExpandDisks` off | on the storage side only | after a VM restart                        |
| Grow a disk, `ExpandDisks` on  | yes                      | in about 10 s; then grow `/` in the guest |
| New blank disk                 | yes                      | once you hot-plug it                      |
| Hot-plug                       | yes, no restart          | in about 11 s, as a new `sda`             |
| Unplug                         | yes                      | gone at once                              |

The dashboard patches the disk's PVC, and Longhorn expands the volume online: nothing is copied.
But the guest runs in a QEMU process (the program on the node that runs the VM), started with the
old size. With KubeVirt's `ExpandDisks` feature gate on, virt-handler (KubeVirt's agent on each
node) resizes the disk of the running QEMU process as soon as the PVC has grown, and the guest
kernel sees the new size at once: only the partition and the filesystem are left to grow. The
gate is alpha in KubeVirt v1.7, and KubeV v1.3's installer does not turn it on: add it to the KubeV
config under `kubevirt.developerConfiguration.featureGates`. The demo environment has it on since
2026-10-28. Without it, the running guest keeps the old size until a restart, which starts a new
QEMU process with the new size. KubeVirt sets no `RestartRequired` condition (the VM status that
asks for a restart) for it either, so the dashboard shows no hint.

A hot-plug starts an attachment pod (a helper pod that connects the volume) on the VM's node. The
dashboard writes the disk into the VM spec, so it survives a restart, and the VM stays
live-migratable (it can still move to another node while running). Unplug removes the disk from
the spec and keeps the DataVolume. Hot-plug and unplug were not tested on Windows.

## Key Takeaways

- Adding and removing a disk is live.
- Growing a disk is online on the storage side; nothing has to be copied. The guest sees the new
  size after a VM restart, which starts a new QEMU process with the new size, or about 10 s after
  the resize when KubeVirt's alpha `ExpandDisks` gate is on; then grow the partition and the
  filesystem in the guest.
- With the gate off, the dashboard shows no "restart required" hint after a resize: plan the
  restart yourself.
- Disks only grow: a grown disk cannot shrink again.

## Clean Up

Unplug `lab-ubuntu-data` if it is still attached (VM page > **Disks** > row menu > **Unplug**).
Then delete it: `kubectl -n kubermatic-virtualization delete dv lab-ubuntu-data`, or delete it
under Storage > Data Volumes. Grown disks cannot shrink again. Keep both VMs: the other labs use
them.

## If It Goes Wrong

| What you see                                      | What to do                                                           |
|---------------------------------------------------|----------------------------------------------------------------------|
| The Resize dialog shows bytes in a "GB" field     | Clear the field and type the size in GB                              |
| VM page > Disks keeps the old size (10Gi)         | Normal: it shows the DataVolume spec; Data Volumes shows the PVC     |
| New Disk preselects the storage class `longhorn`  | Pick `kubev-vms`, the class the VM disks use                         |
| Hotplug Volume also lists running VMs' boot disks | Pick only a disk you created: two VMs writing one disk corrupt it    |
| No "restart required" hint, guest at old size     | `ExpandDisks` is off: restart the VM yourself                        |
| `vda` grown, `/` still at the old size            | Normal with `ExpandDisks` on: `growpart`, then `resize2fs` (step 3b) |

Next: [lab 04, Troubleshooting](../04-troubleshooting/README.md).

<details>
<summary>Reference: timings, feature gates, test notes</summary>

Timings and results from the last run:

| Operation                                                   | Result                          |
|-------------------------------------------------------------|---------------------------------|
| Resize until event `VolumeResizeSuccessful` (PVC)           | seconds (Longhorn grows online) |
| VM restart (`lab-ubuntu`)                                   | ~35 s                           |
| New Disk, 5 GiB on `kubev-vms`, until Bound                 | 10 s, RWX block                 |
| An import on `longhorn` (both classes work)                 | succeeded in 106 s, RWX block   |
| Hot-plug until `sda` shows in the guest                     | ~11 s, live                     |
| Unplug until `sda` is gone in the guest                     | at once; the DataVolume is kept |
| `ExpandDisks` on: resize until QEMU has the new size        | 10 s, no restart                |
| `ExpandDisks` on: resize until the guest's `lsblk` shows it | 12 s, same boot ID              |
| `ExpandDisks` on: `growpart` and `resize2fs` of `/`         | online, 14G -> 15G              |

KubeVirt feature gates on the demo environment: `VMExport`, `HotplugVolumes`, `BlockVolume`,
`ExperimentalIgnitionSupport`, `DataVolumes`, `LiveMigration`, `CPUManager`, `CPUNodeDiscovery`,
`Sidecar`, `Snapshot` and, since 2026-10-28, `ExpandDisks` (alpha in KubeVirt v1.7), which tells
QEMU about a bigger disk. KubeV v1.3's installer turns on `VMExport`, `HotplugVolumes`,
`BlockVolume` and `Snapshot` by itself; more go into its config file under
`kubevirt.developerConfiguration.featureGates`, see
[`kubev-setup/kubevirt-example.yaml`](../../kubev-setup/kubevirt-example.yaml).

Last run on kubev-dc, 2026-10-27, clicked through in the dashboard: `lab-ubuntu` 10 -> 15 GB (guest
saw it after the restart as `vda` 15G, `/` grown to 14G by cloud-init's growpart; VM page > Disks
still showed 10Gi, Storage > Data Volumes 15Gi), `lab-win10` 55 -> 60 GB (C: extended to 59.1 GB),
a blank 5 GB disk created, hot-plugged (visible after ~11 s, kept across a restart) and unplugged.

Run on kubev-dc on 2026-10-28 with `ExpandDisks` on, by CLI on a throwaway clone of `lab-ubuntu`:
PVC 15 -> 16 GiB with `kubectl patch` on `spec.resources.requests.storage`, which is what the
dashboard's Resize changes. The PVC, the VMI status and the running QEMU process had the new size
10 s later, the guest's `lsblk` showed `vda` 16G after 12 s with the same boot ID, and `growpart`
and `resize2fs` grew `/` from 14G to 15G online.

Tested with KubeV v1.3.0, KubeVirt v1.7.4, CDI v1.65.0, Kubernetes v1.34.11, Longhorn v1.10.2, an
Ubuntu 24.04 and a Windows 10 Pro guest; `ExpandDisks` on with the Ubuntu guest only.

</details>
