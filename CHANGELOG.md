# Changelog

Notable changes to the KubeVirt labs. Dates are the commit dates on `main`.

The KubeVirt VMs as a Service offering for KDP keeps its own changelog:
[`kubevirt-vms-as-a-service-via-kdp/CHANGELOG.md`](kubevirt-vms-as-a-service-via-kdp/CHANGELOG.md).

## 2026-11-11

Restructured from separate examples into numbered hands-on labs for VMware admins.

### Added

- `labs/00-setup` to `labs/07-expose-a-vm`: setup, create VMs (Ubuntu, Windows), VM lifecycle,
  disks, troubleshooting, live migration and maintenance, CPU and memory hotplug, expose a VM.
  Labs 02, 04, 05 and 06 come with a `just e2e` self-test.
- Lab 03 covers both states of KubeVirt's alpha `ExpandDisks` gate: with it on, a grown disk
  reaches the running guest without a restart.
- `labs/glossary.md`: the vSphere terms the labs use and their Kubermatic Virtualization names.
- `kubev-setup/README.md`: what the labs need from an environment, and `kubev-setup/health-gate.sh`
  to check it before and after a session.
- `kubernetes-kubeone/README.md`.
- README for newcomers: what Kubermatic Virtualization is made of, the lab map with times, the
  vSphere questions each lab answers, the repository layout and the demo environment. The
  ContainerDays London 2026 talk moves to the top, with a thumbnail of its title slide.
- This changelog.

### Changed

Moved, so links to the old paths break:

| Before                                         | Now                                            |
|------------------------------------------------|------------------------------------------------|
| `linux/kubev-demo-vm-UI.md`                    | `labs/01-create-vms/README.md`                 |
| `windows/kubev-demo-vm-windows-UI.md`          | `labs/01-create-vms/windows.md`                |
| `linux/*.yaml`, `demo-page/`                   | `labs/07-expose-a-vm/`                         |
| `cpu-memory-hotplug/`                          | `labs/06-cpu-memory-hotplug/`                  |
| `hack/`                                        | `kubev-setup/`                                 |
| `hack/demo-setup/`                             | `kubev-setup/demo-environment/`                |
| `kubernetes/kubev-edge-setup/`                 | `kubev-setup/edge/`                            |
| `kubernetes/kubev-edge-setup/kubeone/`         | `kubernetes-kubeone/edge/`                     |
| `kubernetes/kubev-dc/kubeone/`                 | `kubernetes-kubeone/kubev-dc/`                 |
| `windows-server/2008/`, `windows-server/2025/` | `windows/server-2008/`, `windows/server-2025/` |
| `kubevirt.yaml`                                | `kubev-setup/kubevirt-example.yaml`            |

- `kubev-setup/kubevirt-example.yaml` also says how the demo environment's KubeVirt CR differs from
  it.
- The sample VMs in lab 07, `kubev-setup/edge/` and `performance-testing/` carry a repository demo
  key instead of a personal one.
- Typo, dash and dead-link fixes.

### Removed

- `todo.md`: its one open item, the descheduler as an answer to DRS, is now a "not covered yet" row
  in the README.
- Two unused Windows screenshots.

## Before 2026-11-11

The repository grew as separate examples. Paths are as they were then; the table above says where
they are now.

| Date       | Change                                                                                     | Path then                                             |
|------------|--------------------------------------------------------------------------------------------|-------------------------------------------------------|
| 2026-11-03 | VMs as a Service via KDP: Linux VMs live-migrate when their node is drained                | `kubevirt-vms-as-a-service-via-kdp/`                  |
| 2026-10-26 | runbook: add vCPUs and memory to a running VM                                              | `cpu-memory-hotplug/`                                 |
| 2026-10-03 | edge router config for a 5G uplink                                                         | `kubernetes/kubev-edge-setup/edge-network/`           |
| 2026-09-17 | KubeOne clusters whose nodes are KubeVirt VMs (kubev-dc, edge); edge node and router setup | `kubernetes/`                                         |
| 2026-09-16 | VMs as a Service via KDP: the Windows VM demo for ContainerDays Hamburg 2026               | `kubevirt-vms-as-a-service-via-kdp/`                  |
| 2026-09-16 | demo environment: notes on Longhorn storage stability                                      | `hack/demo-setup/issues/`                             |
| 2026-09-09 | sample Ubuntu VM with GPUs passed through                                                  | `gpu/`                                                |
| 2026-09-03 | VMs as a Service via KDP reworked into a deployable service                                | `kubevirt-vms-as-a-service-via-kdp/`                  |
| 2026-09-03 | demo environment: KubeLB cloud controller manager                                          | `hack/demo-setup/kubelb-ccm/`                         |
| 2026-08-31 | demo environment: bastion host on its own VPC subnet                                       | `hack/demo-setup/`                                    |
| 2026-08-09 | guide: a Windows 10 VM from the dashboard                                                  | `windows/kubev-demo-vm-windows-UI.md`                 |
| 2026-08-05 | guide: an Ubuntu VM from the dashboard                                                     | `linux/kubev-demo-vm-UI.md`                           |
| 2026-08-05 | Packer: the golden image uploads as a Block volume; a Justfile replaces the Makefile       | `packer/windows-10/`                                  |
| 2026-07-27 | Ubuntu samples: namespace fixed for Kubermatic Virtualization                              | `linux/`                                              |
| 2026-07-15 | storage class `kubev-vms` for Longhorn                                                     | `hack/storage-classes/`                               |
| 2026-03-24 | VMs as a Service via KDP: first example; reference KubeVirt settings for the examples      | `kubevirt-vms-as-a-service-via-kdp/`, `kubevirt.yaml` |
| 2026-02-12 | README: the ContainerDays London 2026 talk                                                 | `README.md`                                           |
| 2026-02-11 | Windows XP sample; Windows Server 2008 deployable                                          | `windows/windows-xp/`, `windows-server/2008/`         |
| 2026-02-10 | Windows 10: snapshot and restore sketch                                                    | `windows/windows-10/snapshot-restore/`                |
| 2026-02-09 | Windows Server 2025 sample; storage test results for Windows VMs (SATA bus, CephFS)        | `windows-server/2025/`, `performance-testing/`        |
| 2026-02-08 | Packer build of a Windows 10 golden image; storage tests with fio                          | `packer/`, `performance-testing/`                     |
| 2026-02-08 | Windows samples in one folder per version; Windows Server 2008 started                     | `windows/`, `windows-server/2008/`                    |
| 2026-02-06 | VM image registry and an Ubuntu image upload script                                        | `hack/`                                               |
| 2026-02-05 | Windows 11 samples, minimal and full                                                       | `windows/`                                            |
| 2026-01-31 | first examples: Ubuntu VM with Service, Ingress and a demo page; Windows 10 VM             | `linux/`, `demo-page/`, `windows/`                    |
