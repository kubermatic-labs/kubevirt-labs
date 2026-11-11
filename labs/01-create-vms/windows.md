# Creating a Demo Windows 10 VM via the Kubermatic Virtualization UI

Step-by-step guide for creating a working **Windows 10** VM through the **Kubermatic
Virtualization (KubeV)** dashboard: **Virtual Machines > + New VM**, or
`<dashboard-url>/virtual-machines/create`.

This is the Windows counterpart to the [Ubuntu guide](README.md). The Windows
disk comes from the **golden image** (built with Packer, see [`packer/`](../../packer/README.md)),
which the dashboard lists under Storage > Images as **`Windows 10 Golden Image`**, backed by
the Block PVC `windows-10-golden` in `kubermatic-virtualization`.

**Glossary:** [vSphere terms and their KubeV names](../glossary.md).

> [!IMPORTANT]
> **The three things that break Windows VMs from the UI:**
>
> 1. **Instance type** - at least **`u1.large`** (2 vCPU / 8 GiB), Windows 10 needs it. Not
>    `cx1.*`, `m1.*`, `n1.*` or `rt1.*`: they never schedule on the demo nodes
>    ([which types work](README.md#quick-reference-which-instance-type-can-i-use)).
> 2. **Storage Class + Volume Mode** - **`kubev-vms`** and **`Block`**, the class and mode of the
>    golden image the disk is cloned from. A `Filesystem` target makes the clone hang.
> 3. **Operating System** - the preset **`Microsoft Windows 10 (virtio)`**, with Firmware and the
>    disk Bus left on **`Automatic`**. The preset brings UEFI with Secure Boot, Hyper-V
>    enlightenments (paravirtual features that speed up Windows on KVM), the virtio disk bus and
>    a 3600 s shutdown grace period.

---

## Steps

Open **Virtual Machines** in the left nav > **+ New VM** (top right), then walk the
sections top to bottom.

### 1. Basic

- **Name:** `lab-win10` - the [labs](../../README.md) look for this name
- **Node:** leave on **Auto-select** - do not pin a node.
- **Run Strategy:** `Always`
- **Operating System:** `Microsoft Windows 10 (virtio)` (type `windows 10` to filter)

### 2. CPU / Memory + Firmware

The **VM Type** list is sorted alphabetically, so `cx1.*` (Compute Exclusive) sits at
the top - **that is the trap**. Search for and select **`u1.large`** instead.

- **VM Type:** `u1.large` (2 vCPU / 8 GiB)
- **Firmware:** `Automatic` - the preset brings UEFI with Secure Boot; the VM page then
  shows Firmware `N/A`

> [!NOTE]
> **More than 2 vCPUs:** Windows 10 Pro uses at most 2 CPU sockets, and the Windows
> presets put every vCPU in its own socket (`preferredCPUTopology: sockets`). On
> `u1.xlarge` (4 vCPU) Windows therefore sees 2. Pick **Custom** instead and set
> 1 socket x N cores: with 1 x 4 cores and 16 GB, Windows sees all 4 vCPUs.

### 3. Disks - the golden image, Block on kubev-vms

Configure Disk 1:

- **Type:** `Image`
- **Value:** **`Windows 10 Golden Image`** (the published golden)
- **Size (GB):** `55` (at least the 50 GiB of the golden)
- **Storage Class:** **`kubev-vms`**
- **Boot Order:** `1`
- **Advanced options:**
  - **Access Mode:** `ReadWriteMany`
  - **Cache:** `Automatic`
  - **Bus:** `Automatic` (the preset's virtio; the screenshot below still shows `scsi`)
  - **Volume Mode:** `Block`

  Left on `Automatic`, Access Mode and Volume Mode also come out as `ReadWriteMany` and
  `Block` on `kubev-vms`.

![Disk 1: the Windows 10 Golden Image on kubev-vms, Block volume mode](.assets/windows/disks.png)

C: starts at 46.3 GB, also on a 55 GB disk. Extend it once after the first boot: Disk
Management > **Extend Volume** (C: is the last partition), or see
[lab 03, Disks](../03-disks/README.md).

### 4. Networking

The same tenant network as the Ubuntu VM, so the labs can reach both VMs:

- **VPC:** `tenant-vpc-01`
- **Subnet:** `tenant-subnet-01 (10.166.10.0/24)`

![NIC 1 on tenant-vpc-01 / tenant-subnet-01 (screenshot from the Ubuntu guide)](.assets/07-networking.jpg)

### 5. Cloud Init - **leave OFF**

Windows does **not** use cloud-init. The login is baked into the golden image by
sysprep, so **skip Cloud Init**. On first boot Windows finishes sysprep (the clone gets
its own machine ID) and logs in automatically as:

| User   | Password |
|--------|----------|
| `root` | `toor`   |

### 6. Create

Click **Create VM**. The VM goes `Provisioning` (CDI clones the golden into a
`kubev-vms` Block disk) -> `Starting` -> `Running`, then Windows runs its **first-boot
sysprep** (a few minutes, usually one reboot) before the desktop is ready.
The clone of the 50 GB golden took 16 min on the demo environment: create the VM
well before you need it.

---

## Access the VM

- **Dashboard:** the VM's detail page > **Console / VNC** (auto-login `root` / `toor`).
- **CLI (VNC):** `virtctl -n kubermatic-virtualization vnc lab-win10`, with a local VNC viewer.
- **RDP:** the golden image opens port 3389, but the VM's IP sits on a VPC subnet: RDP works
  from inside that VPC (another VM there, or the probe of
  [lab 05](../05-live-migration-and-maintenance/README.md)), not from your laptop unless your
  environment owner routes the subnet.

Next: [lab 02, VM lifecycle](../02-vm-lifecycle/README.md).
[Lab 05, Live migration and maintenance](../05-live-migration-and-maintenance/README.md) uses this
VM and `lab-ubuntu`.

---

## Troubleshooting

- **VM stuck in `ErrorUnschedulable`** - a `cx1.*`/`m1/n1/rt1` instance type. The disk
  clones fine but the launcher pod can never be placed. Delete and recreate with
  `u1.large` (a stuck VM can't switch type in place). See the
  [Ubuntu guide](README.md#troubleshooting-vm-stuck-in-errorunschedulable)
  for the exact diagnostics.
- **Stuck in `Provisioning` / clone never finishes** - the disk is not on `kubev-vms` /
  `Block`, or Longhorn couldn't schedule the new volume. Recreate the disk as `kubev-vms` +
  `Block`; for the cluster-side Longhorn tuning see
  [Cluster prerequisites: Longhorn storage](../../packer/README.md#cluster-prerequisites-longhorn-storage).
- **The golden shows in the image picker, but the clone never starts** - the Image only
  points at the PVC `windows-10-golden`, which must exist and be `Bound`:
  `kubectl -n kubermatic-virtualization get pvc windows-10-golden`. If it is not, ask your
  environment owner.
