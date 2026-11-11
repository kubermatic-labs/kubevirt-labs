# Creating a Demo Ubuntu VM via the Kubermatic Virtualization UI

Step-by-step guide for creating a working Ubuntu VM through the **Kubermatic Virtualization
(KubeV)** dashboard: **Virtual Machines > + New VM**, or `<dashboard-url>/virtual-machines/create`
(on the Kubermatic demo environment: <http://kubev.dc.k8c.io:8080/virtual-machines/create>).

Some settings in the form look fine but leave the VM stuck forever. This guide walks the whole
form and calls out the two choices that matter.

Lab 01 creates two VMs: `lab-ubuntu` on this page, `lab-win10` in [windows.md](windows.md).

**Glossary:** [vSphere terms and their KubeV names](../glossary.md).

> [!IMPORTANT]
> **The two choices that matter:**
>
> 1. **Instance type** - pick a **`u1.*` (Universal)** or `o1.*` type.
>    Do **not** pick `cx1.*`, `m1.*`, `n1.*` or `rt1.*`. Those need dedicated
>    CPUs (`cpumanager=true`) and/or huge pages, which the demo nodes
>    don't have, so the VM never schedules (`ErrorUnschedulable`).
> 2. **Storage Class** - pick **`kubev-vms`**, the class of the other VM disks and the labs.

---

## Quick reference: which instance type can I use?

The VM nodes of the demo environment are plain nodes: `cpumanager=false` and
`hugepages-2Mi = 0`. Any instance type that requires dedicated CPU placement or huge pages
can therefore never be scheduled. To check other nodes, use the last command under
[Troubleshooting](#troubleshooting-vm-stuck-in-errorunschedulable).

| Family   | Class             | Dedicated CPU | Huge pages | Works on the demo environment  |
|----------|-------------------|---------------|------------|--------------------------------|
| **`u1`** | Universal         | no            | no         | **yes - use this**             |
| **`o1`** | Overcommitted     | no            | no         | yes                            |
| `cx1`    | Compute Exclusive | yes           | 2Mi        | no, unschedulable              |
| `m1`     | Memory Intensive  | no            | 2Mi        | no, unschedulable (huge pages) |
| `n1`     | Network / DPDK    | yes           | 1Gi        | no, unschedulable (+ DPDK)     |
| `rt1`    | Real Time         | yes           | yes        | no, unschedulable              |

For an Ubuntu VM, **`u1.medium`** (1 vCPU / 4 GiB) is a good default.
Use `u1.large` (2 vCPU / 8 GiB) if you need more.

---

## Steps

### 1. Open the create form

Go to **Virtual Machines** in the left nav and click **+ New VM** (top right).

![Virtual Machines list with the New VM button](.assets/01-vm-list.jpg)

> In this list, `my-demo-vm` (instance type `cx1.large`) spins with no IP: the trap from
> step 3. Every running VM uses `o1.micro`, `u1.large` or a custom type.

### 2. Basic

- **Name:** `lab-ubuntu` - the [labs](../../README.md) look for this name (the screenshots show an
  older one)
- **Node:** leave on **Auto-select** - do not pin a node.
- **Run Strategy:** `Always`
- **Operating System:** the Ubuntu preset (preference `ubuntu`: virtio disk bus, BIOS)

![Basic section filled in](.assets/02-basic.jpg)

### 3. CPU / Memory - the important one

Open the **CPU / Memory** section. The **VM Type** list is sorted
alphabetically, so `cx1.*` (Compute Exclusive) sits right at the top. **This is
the trap** - those types demand dedicated CPUs and huge pages the cluster
doesn't have.

![VM Type list defaulting to cx1 types](.assets/03-cpu-memory-cx1-trap.jpg)

Type `u1.medium` in the search box and select it (1 vCPU, 4 GiB). Leave
Firmware on `Automatic`.

![u1.medium selected](.assets/04-cpu-memory-u1medium.jpg)

### 4. Disks - image and storage class

In the **Disks** section, configure Disk 1:

- **Type:** `Image`
- **Value:** `Ubuntu 24 (06.2024)` (from the image picker)
- **Size (GB):** `10` (default is fine)
- **Storage Class:** **`kubev-vms`**
- **Boot Order:** `1`

![Storage class dropdown showing kubev-vms, longhorn, longhorn-static](.assets/05-disk-storageclass-dropdown.jpg)

![Disk configured with Ubuntu image and kubev-vms](.assets/06-disk-configured.jpg)

### 5. Networking

Add the NIC to the tenant network the other VMs use:

- **VPC:** `tenant-vpc-01`
- **Subnet:** `tenant-subnet-01 (10.166.10.0/24)`

![Networking with VPC and subnet selected](.assets/07-networking.jpg)

### 6. Cloud Init

Leave **Enable Cloud Init** on, Driver `virtio`, and set a login:

- **Username:** `demo`
- **Authentication:** `Password`
- **Password:** `demo` (demo credential only)

Not `admin`: the Ubuntu 24.04 image already has a group `admin`, so cloud-init cannot create
that user and every login answers "Login incorrect". The same goes for other existing group
names such as `sudo` or `users`.

![Cloud Init with username and password](.assets/08-cloud-init.jpg)

### 7. Create and wait

Click **Create VM** (top right). The VM goes through:

`Provisioning` (CDI imports the Ubuntu image) -> `Starting` -> `Running`.

The first boot takes a couple of minutes while the image is imported into the
`kubev-vms` PVC. When it's done the card shows a green check and an IP.

![The new VM running next to the failed my-demo-vm](.assets/09-vm-running.jpg)

> Side by side: the new VM (`u1.medium`) is **Running** with an IP, while `my-demo-vm`
> (`cx1.large`) is still stuck with no IP.

---

## Verify from the CLI

```bash
# VM + VMI should reach Running / Ready=True
kubectl -n kubermatic-virtualization get vm,vmi lab-ubuntu

# Image import progress (should climb to 100% Succeeded)
kubectl -n kubermatic-virtualization get dv lab-ubuntu-disk0

# Disk must be bound on the kubev-vms storage class
kubectl -n kubermatic-virtualization get pvc lab-ubuntu-disk0
```

## Access the VM

- **Dashboard:** the VM's detail page > **Console / VNC**, login `demo` / `demo`.
- **CLI:** `virtctl -n kubermatic-virtualization console lab-ubuntu` (serial console, leave it
  with `Ctrl+]`), or `virtctl -n kubermatic-virtualization vnc lab-ubuntu` with a local VNC viewer.
- **SSH:** the VM's IP sits on a VPC subnet, which only machines inside that VPC reach, unless your
  environment owner routes it. `virtctl ssh` cannot reach it either. Use the console, or SSH from
  another VM on the subnet.

For exposing an app over HTTP, see [lab 07, Expose a VM](../07-expose-a-vm/README.md).

Next: [create the Windows VM](windows.md), then [lab 02, VM lifecycle](../02-vm-lifecycle/README.md):
clone this VM and see what it is made of.

---

## Troubleshooting: VM stuck in `ErrorUnschedulable`

This is what happens when you leave the instance type on a `cx1.*` (or `m1/n1/rt1`)
type. The disk imports fine, but the VM's launcher pod can never be placed.

**Symptoms**

- VM `printableStatus: ErrorUnschedulable`, VMI stuck in `Scheduling`.
- `DataVolumesReady: True` (storage is fine) but `PodScheduled: False`.
- The `virt-launcher-<vm>` pod stays `Pending` indefinitely.

**Diagnose**

```bash
VM=my-demo-vm   # the stuck VM
kubectl -n kubermatic-virtualization get vm $VM -o jsonpath='{.status.printableStatus}{"\n"}'

# The scheduler message tells you why:
kubectl -n kubermatic-virtualization describe pod -l vm.kubevirt.io/name=$VM | grep -A3 Events
#   0/5 nodes are available: 2 node(s) didn't match Pod's node affinity/selector,
#   3 node(s) had untolerated taint(s).

# The launcher pod requires a cpumanager node + huge pages:
kubectl -n kubermatic-virtualization get pod -l vm.kubevirt.io/name=$VM \
  -o jsonpath='{.items[0].spec.nodeSelector}{"\n"}'
#   {"cpumanager":"true", ...}

# But no node has either:
kubectl get nodes -o custom-columns='NODE:.metadata.name,CPUMANAGER:.metadata.labels.cpumanager,HUGEPAGES-2MI:.status.allocatable.hugepages-2Mi'
#   kubev-demo-env-wk-1   false   0
```

**Fix**

Recreate the VM with a `u1.*` / `o1.*` instance type (see step 3). A stuck VM
can't be "moved" to another type in place - delete it and create a new one.
