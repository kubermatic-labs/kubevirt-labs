# Glossary: vSphere to KubeV

The vSphere terms the labs use, with their name on Kubermatic Virtualization (KubeV) v1.3 and the
lab that shows it. KubeV runs VMs with KubeVirt on Kubernetes, so most names are Kubernetes objects.

| vSphere                        | KubeV                                                                                          | Lab                                               |
|--------------------------------|------------------------------------------------------------------------------------------------|---------------------------------------------------|
| VM (.vmx)                      | VirtualMachine: the stored definition plus a `runStrategy`                                     | [02](02-vm-lifecycle/README.md)                   |
| powered-on VM                  | VirtualMachineInstance (VMI) and its virt-launcher pod, which runs QEMU/KVM                    | [02](02-vm-lifecycle/README.md)                   |
| ESXi host                      | node, a Kubernetes machine that runs VMs                                                       | [02](02-vm-lifecycle/README.md)                   |
| VM folder                      | namespace, which groups Kubernetes objects like a folder                                       | [03](03-disks/README.md)                          |
| Guest OS                       | preference, the dashboard's Operating System preset, e.g. `ubuntu`                             | [01](01-create-vms/README.md)                     |
| CPU and memory size            | instance type such as `u1.medium`; `cx1`, `m1`, `n1`, `rt1` never schedule on the demo nodes   | [01](01-create-vms/README.md)                     |
| VMDK                           | DataVolume, filled by CDI, and its PVC (the claim for storage)                                 | [03](03-disks/README.md)                          |
| datastore                      | StorageClass, `kubev-vms`: Longhorn volumes, RWX, Block                                        | [03](03-disks/README.md)                          |
| vSAN copies                    | Longhorn replicas of each volume, on different nodes                                           | [02](02-vm-lifecycle/README.md)                   |
| port group                     | Kube-OVN subnet in a VPC, attached through a NetworkAttachmentDefinition (NAD)                 | [01](01-create-vms/README.md)                     |
| template                       | golden image, under Storage > Images in the dashboard                                          | [01](01-create-vms/windows.md)                    |
| guest customization            | cloud-init for Linux; a sysprep'd golden image for Windows                                     | [01](01-create-vms/README.md)                     |
| VMware Tools                   | QEMU guest agent and VirtIO drivers                                                            | [02](02-vm-lifecycle/README.md)                   |
| VM console                     | VM page > Console (VNC or Serial), or `virtctl console`                                        | [01](01-create-vms/README.md)                     |
| Power On                       | Start, which sets `runStrategy: Always`                                                        | [02](02-vm-lifecycle/README.md)                   |
| Shut Down Guest OS             | Stop: an ACPI shutdown, `runStrategy: Halted`                                                  | [02](02-vm-lifecycle/README.md)                   |
| Power Off                      | no dashboard action: `virtctl stop --force --grace-period 0`                                   | [02](02-vm-lifecycle/README.md)                   |
| Suspend                        | Pause, which suspends the guest inside the same pod                                            | [02](02-vm-lifecycle/README.md)                   |
| Restart Guest OS               | Restart: a new VMI and pod, maybe on another node, same IP                                     | [02](02-vm-lifecycle/README.md)                   |
| Clone to Virtual Machine       | `just clone`, a VirtualMachineClone; KubeV v1.3 has no clone button                            | [02](02-vm-lifecycle/README.md)                   |
| Extend a VMDK                  | Storage > Data Volumes > Resize; the guest sees it after a restart, or live with `ExpandDisks` | [03](03-disks/README.md)                          |
| Add a hard disk                | Storage > Data Volumes > New Disk, then Disks > Hotplug Volume                                 | [03](03-disks/README.md)                          |
| Monitor > Tasks and Events     | the VM's Events tab, and View Conditions for errors without an event                           | [04](04-troubleshooting/README.md)                |
| Monitor > Performance          | the Monitoring tab: allocation, not utilisation, and only with Prometheus                      | [04](04-troubleshooting/README.md)                |
| vMotion                        | Migrate on the VM page: a live migration to another node                                       | [05](05-live-migration-and-maintenance/README.md) |
| maintenance mode               | `kubectl drain`: cordon the node, live-migrate its VMs away                                    | [05](05-live-migration-and-maintenance/README.md) |
| vSphere HA                     | `runStrategy: Always` restarts a crashed VM; a lost host needs fencing first                   | [05](05-live-migration-and-maintenance/README.md) |
| CPU Hot Plug, Memory Hot Add   | `LiveUpdate`, a manual cluster switch: a live migration into a bigger pod                      | [06](06-cpu-memory-hotplug/README.md)             |
| load balancer in front of a VM | Service for a stable name in the cluster, Ingress for HTTPS from outside                       | [07](07-expose-a-vm/README.md)                    |
| Take Snapshot                  | VirtualMachineSnapshot, `just snapshot`; KubeV v1.3 has no snapshot button                     | [08](08-snapshots-and-rollback/README.md)         |
| Revert to Snapshot             | VirtualMachineRestore onto the same VM, `just rollback`: a new disk, the VM stays stopped      | [08](08-snapshots-and-rollback/README.md)         |

Back to the [labs](../README.md).
