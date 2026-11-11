# KubeV Setup

For environment owners: what a Kubermatic Virtualization (KubeV) v1.3 cluster needs before learners
start the [labs](../labs/00-setup/README.md), a read-only health gate, and sample setups.

## What the Labs Need

- **2+ nodes that take VMs** (labs 05, 06): uncordoned, without a `NoSchedule` or `NoExecute`
  taint. A live migration needs a second node.
- **The storage class `kubev-vms`** (labs 01-07): RWX (ReadWriteMany) Block volumes, so two nodes
  can attach a disk during a migration. Lab 06 leaves the access mode to the class's CDI
  StorageProfile, which must hand out RWX Block. For Longhorn, use
  [`storage-classes/sc.kubev-vms.longhorn.yaml`](storage-classes/sc.kubev-vms.longhorn.yaml): its
  `migratable: "true"` gives RWX Block volumes, where Longhorn would otherwise serve RWX over NFS.
- **A VPC subnet** (labs 01, 04-06): VPC `tenant-vpc-01`, subnet `tenant-subnet-01` and its NAD
  `kubermatic-virtualization-tenant-subnet-01-sn` in the namespace `kubermatic-virtualization`.
  Lab 04 needs `kubermatic-virtualization-tenant-subnet-02-sn` to be absent.
- **The Windows golden image** (labs 01-03, 05): the Block PVC `windows-10-golden` on `kubev-vms`
  in `kubermatic-virtualization`, shown in the dashboard as the image `Windows 10 Golden Image`.
  Build it with [`packer/`](../packer/README.md).
- **An Ubuntu image** (lab 01): `Ubuntu 24 (06.2024)` in the dashboard's image picker.
- **Images from the internet** (labs 04-07): the nodes pull
  `quay.io/kubermatic-virt-disks/ubuntu:24.04-amd64` and `nicolaka/netshoot:v0.13`.
- **KubeVirt feature gates**: `Snapshot` (lab 02's clone) and `HotplugVolumes` (lab 03's
  hot-plug), both of which KubeV v1.3's installer turns on. Optional: `ExpandDisks` (alpha), so a
  running guest sees a grown disk without a restart (lab 03); add it to the KubeV config under
  `kubevirt.developerConfiguration.featureGates`. [`kubevirt-example.yaml`](kubevirt-example.yaml)
  shows an example KubeVirt CR and how the demo environment differs from it.
- **Prometheus** (lab 04), only for the dashboard's Monitoring tab: KubeV v1.3 bundles none.
- **Rights**: learners need their namespace; labs 05 and 06 need cluster-admin, and lab 02's
  `just chain` reads `longhorn-system`.

Namespace, network and VM names can differ: learners set them through the variables in
[lab 00](../labs/00-setup/README.md#how-just-works). The storage class name `kubev-vms` is fixed in
labs 04, 06 and 07.

## Health Gate

[`health-gate.sh`](health-gate.sh) checks the cluster before and after a demo or a change. It only
reads. It uses `KUBEV_KUBECONFIG`, then `KUBECONFIG`, then `~/.kube/config`. Set `KUBEV_DASHBOARD`
to your dashboard URL: the default is the Kubermatic demo environment's.

```bash
export KUBEV_DASHBOARD=https://kubev.example.com   # your dashboard URL
./health-gate.sh before-demo                       # the optional label goes into the first line
```

It prints one line per check and ends with `GATE OK` (exit code 0) or `GATE FAILED` (exit code 1):

- all nodes `Ready`
- every Longhorn instance manager `running`, with its pod IP equal to its Kube-OVN IP
- no Longhorn volume `faulted`
- every VM `Running` or `Stopped`
- the dashboard answers HTTP 200
- the KubeVirt CR at `vmRolloutStrategy: Stage` and phase `Deployed`

So it fails while lab 04's broken VMs exist, while lab 06 has the cluster on `LiveUpdate`, and while
a VM is paused or still starting.

## What Is in This Folder

| Path                                                                   | What it is                                                                                                                                   |
|------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------|
| [`health-gate.sh`](health-gate.sh)                                     | the health gate above                                                                                                                        |
| [`kubevirt-example.yaml`](kubevirt-example.yaml)                       | an example KubeVirt CR, with how the demo environment differs from it                                                                        |
| [`storage-classes/`](storage-classes/)                                 | the `kubev-vms` StorageClass for Longhorn                                                                                                    |
| [`vm-image-registry.yaml`](vm-image-registry.yaml)                     | an nginx in `kube-system` that serves VM disk images over HTTP from a PVC; set its PVC's storage class (`kubev-main`) to one you have        |
| [`00_upload_oci_vm_image_ubuntu.sh`](00_upload_oci_vm_image_ubuntu.sh) | packs the Ubuntu 24.04 cloud image into a container disk image and pushes it; set `REGISTRY_REPO` to a registry you own                      |
| [`demo-environment/`](demo-environment/README.md)                      | notes on the Kubermatic demo environment: a bastion VM, a KubeLB CCM and a Longhorn stability write-up. Specific to that environment         |
| [`edge/`](edge/README.md)                                              | a portable stack: an LTE router and KubeV on a mini-PC. Its KubeOne layer is in [`../kubernetes-kubeone/edge/`](../kubernetes-kubeone/edge/) |

KubeOne clusters whose nodes are KubeVirt VMs live in
[`../kubernetes-kubeone/`](../kubernetes-kubeone/README.md).
