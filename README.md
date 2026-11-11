# KubeVirt Labs

Hands-on labs for Kubermatic Virtualization (KubeV), the KubeVirt-based VM platform with its own web
dashboard, written for VMware admins and partner engineers. You need a KubeV environment (dashboard
URL and kubeconfig) and a bash shell on macOS, Linux or WSL.

## Talks

- ContainerDays London 2026, Windows on KubeVirt:
  [slides](https://docs.google.com/presentation/d/1hGCvJqT55tIRZRPwNfIibjv-Foo_l4GdT0FOTSEsWPM/edit?usp=sharing)

  <a href="https://docs.google.com/presentation/d/1hGCvJqT55tIRZRPwNfIibjv-Foo_l4GdT0FOTSEsWPM/edit?usp=sharing"><img src=".assets/containerdays-london-2026-windows-on-kubevirt.png" width="480" alt="Title slide: Ctrl+Alt+Deploy, Windows Workloads as VMs on Kubernetes"></a>

## What KubeV Is Made Of

KubeV runs VMs on Kubernetes: a VM is a Kubernetes object, and a running VM is a QEMU/KVM process in
a pod on one of the nodes. The parts the labs touch:

| Part          | What it does                                                         | Closest in vSphere     |
|---------------|----------------------------------------------------------------------|------------------------|
| Kubernetes    | the cluster: nodes, scheduling, and the API the other parts extend   | vCenter and ESXi hosts |
| KubeVirt      | starts, stops, migrates and changes the VMs                          | the ESXi hypervisor    |
| CDI           | imports, uploads and clones disk images into volumes                 | deploy from a template |
| Kube-OVN      | the VM network: VPCs and subnets; a VM keeps its IP when it migrates | port groups, NSX       |
| Storage (CSI) | the VM disks; the demo environment uses Longhorn                     | datastores, vSAN       |
| Dashboard     | the web UI for VMs, images, networks and storage                     | vSphere Client         |

The [glossary](labs/glossary.md) maps every vSphere term the labs use to its KubeV name, from the
.vmx file to vSphere HA.

## Start Here

1. Set up your laptop and check your access: [lab 00, Setup](labs/00-setup/README.md).
2. Create an Ubuntu and a Windows VM in the dashboard:
   [lab 01, Create VMs](labs/01-create-vms/README.md). The Windows VM's disk clone took 16 min on
   the demo environment: start it early.
3. Continue in order, or pick a lab by the question you have, below.

## Learning Path

| #  | Lab                                                                                | You learn                                                   | Time   | Needs                         |
|----|------------------------------------------------------------------------------------|-------------------------------------------------------------|--------|-------------------------------|
| 00 | [Setup](labs/00-setup/README.md)                                                   | tools, kubeconfig, access checks, lab names                 | -      | a kubeconfig                  |
| 01 | [Create VMs](labs/01-create-vms/README.md)                                         | the create form and the settings that break a VM            | 30 min | dashboard                     |
| 02 | [VM lifecycle](labs/02-vm-lifecycle/README.md)                                     | start, stop, pause, restart, clone; what a VM is made of    | 20 min | dashboard, CLI                |
| 03 | [Disks](labs/03-disks/README.md)                                                   | grow, add and hot-plug a disk                               | 20 min | dashboard, CLI optional       |
| 04 | [Troubleshooting](labs/04-troubleshooting/README.md)                               | find why a VM does not start                                | 20 min | dashboard, CLI                |
| 05 | [Live migration and maintenance](labs/05-live-migration-and-maintenance/README.md) | vMotion, maintenance mode, host failure                     | 30 min | dashboard, CLI, cluster-admin |
| 06 | [CPU and memory hotplug](labs/06-cpu-memory-hotplug/README.md)                     | add vCPUs and memory to a running VM                        | 20 min | dashboard, CLI, cluster-admin |
| 07 | [Expose a VM](labs/07-expose-a-vm/README.md)                                       | reach a web server in a VM through a Service and an Ingress | 20 min | CLI, an ingress controller    |
| 08 | [Snapshots and rollback](labs/08-snapshots-and-rollback/README.md)                 | snapshot a VM, roll it back; why a snapshot is no backup    | 20 min | CLI, dashboard optional       |

Labs 05 and 06 change the cluster for everyone on it: ask your environment owner first.

## Which Lab Answers Which Question

| You ask (vSphere)               | Short answer on KubeV v1.3                                                             | Lab |
|---------------------------------|----------------------------------------------------------------------------------------|-----|
| vMotion?                        | yes: **Migrate** on the VM page; the test probe lost 1-2 pings                         | 05  |
| Maintenance mode?               | `kubectl drain` live-migrates the VMs off a node; no dashboard action found            | 05  |
| vSphere HA?                     | a crashed VM restarts by itself; after a host loss only once the host is fenced        | 05  |
| Hot add CPU and memory?         | live, but only after a manual, unsupported cluster switch                              | 06  |
| Extend a VMDK, add a disk?      | yes, live; a grown disk needs a VM restart unless KubeVirt's alpha `ExpandDisks` is on | 03  |
| Clone, templates?               | golden images; no clone button, `just clone` does it                                   | 02  |
| Force power off?                | not in the dashboard: `virtctl stop --force --grace-period 0`                          | 02  |
| Tasks and events?               | the VM's Events tab, and View Conditions when there is no event                        | 04  |
| Performance charts?             | the Monitoring tab shows allocation, not utilisation, and needs a Prometheus           | 04  |
| Why does my new VM never start? | check the instance type (`u1`, not `cx1`) and the storage class `kubev-vms`            | 01  |
| Snapshot, revert to snapshot?   | yes, from the CLI, no button; on Longhorn a rollback deletes the VM's snapshots        | 08  |
| Backup, import from VMware?     | not covered yet                                                                        | -   |
| DRS, load balancing?            | not covered yet (candidate: kubernetes-sigs/descheduler)                               | -   |

## Repository Layout

| Folder                                                                              | What is in it                                                                                      |
|-------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------|
| [`labs/`](labs/)                                                                    | the labs 00-08 and the glossary                                                                    |
| [`kubev-setup/`](kubev-setup/README.md)                                             | for environment owners: what the labs need, the health gate, an example KubeVirt CR, sample setups |
| [`windows/`](windows/)                                                              | notes and manifests for Windows 10, 11, XP, Server 2008 and Server 2025 guests                     |
| [`packer/`](packer/README.md)                                                       | build the Windows 10 golden image with Packer                                                      |
| [`gpu/`](gpu/gpu-passthrough-demo.md)                                               | a sample Ubuntu VM with GPUs passed through                                                        |
| [`performance-testing/`](performance-testing/storage/README.md)                     | basic storage performance tests with fio                                                           |
| [`kubevirt-vms-as-a-service-via-kdp/`](kubevirt-vms-as-a-service-via-kdp/README.md) | VMs and their networks as a self-service offering in the Kubermatic Developer Platform (KDP)       |
| [`kubernetes-kubeone/`](kubernetes-kubeone/README.md)                               | KubeOne clusters whose nodes are KubeVirt VMs                                                      |

## The Kubermatic Demo Environment

The labs' default names are those of Kubermatic's own demo environment, which is reachable only
from Kubermatic's internal network:

| What      | Where                                                                                          |
|-----------|------------------------------------------------------------------------------------------------|
| Dashboard | <http://kubev.dc.k8c.io:8080/>                                                                 |
| Grafana   | <http://kubev.dc.k8c.io:3000/> with the dashboard's login: VM metrics, logs, serial consoles   |
| Names     | [lab 00, Names on the Demo Environment](labs/00-setup/README.md#names-on-the-demo-environment) |
| Health    | [`kubev-setup/health-gate.sh`](kubev-setup/README.md#health-gate), before and after a session  |

## Tested With

Labs 02-07 last ran on 2026-10-27 with KubeV v1.3.0, KubeVirt v1.7.4, CDI v1.65.0, Kubernetes
v1.34.11, Kube-OVN v1.15.16 and Longhorn v1.10.2, on Ubuntu 24.04 and Windows 10 Pro guests; lab 07
up to its Service step, as the demo environment has no ingress controller for its Ingress step.
