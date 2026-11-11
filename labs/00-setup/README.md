# Setup: Tools, Access and Names

Prepare your laptop for the Kubermatic Virtualization (KubeV) labs and check your access before
[lab 01](../01-create-vms/README.md). The dashboard steps need only a browser.

**Glossary:** [vSphere terms and their KubeV names](../glossary.md).

**At a glance:** needs your laptop and a kubeconfig | changes the cluster: no

## What to Get from Your Environment Owner

- the dashboard URL and a login
- a kubeconfig for the cluster
- the names of your namespace, VPC, subnet, storage class and Windows image, if they differ from
  [Names on the Demo Environment](#names-on-the-demo-environment)
- permission to run labs 05 and 06: both change the cluster and need cluster-admin

## Install the Tools

| Tool      | Used for                                        | Get it                                                                                            |
|-----------|-------------------------------------------------|---------------------------------------------------------------------------------------------------|
| `kubectl` | the Kubernetes CLI, in every lab                | [kubernetes.io](https://kubernetes.io/docs/tasks/tools/)                                          |
| `virtctl` | the KubeVirt CLI: console, start, stop, migrate | below, at the server's version                                                                    |
| `just`    | runs the lab recipes (labs 02, 04, 05, 06)      | [casey/just](https://github.com/casey/just)                                                       |
| `jq`      | reads JSON in the recipes                       | [jqlang/jq](https://github.com/jqlang/jq)                                                         |
| `perl`    | text edits in the recipes                       | usually installed already: `perl -v`                                                              |
| `bash`    | the shell every recipe runs in                  | on macOS and Linux already; on Windows use [WSL](https://learn.microsoft.com/windows/wsl/install) |

Match `virtctl` to the cluster's KubeVirt version, as a newer `virtctl` has broken the console
tunnel before. Read the version (or ask your environment owner), then download that release from
[KubeVirt's GitHub releases](https://github.com/kubevirt/kubevirt/releases):

```bash
VERSION=$(kubectl -n kubevirt get kubevirt kubevirt -o jsonpath='{.status.observedKubeVirtVersion}')
OS=linux; ARCH=amd64   # or darwin / arm64
curl -fLo virtctl "https://github.com/kubevirt/kubevirt/releases/download/${VERSION}/virtctl-${VERSION}-${OS}-${ARCH}"
chmod +x virtctl   # then move it into a folder on your PATH, e.g. /usr/local/bin
virtctl version    # client and server version should match
```

## Connect and Check Your Access

```bash
export KUBECONFIG=$HOME/kubev-kubeconfig   # the file from your environment owner
kubectl -n kubermatic-virtualization get vm
kubectl auth can-i create virtualmachines.kubevirt.io -n kubermatic-virtualization   # every lab
kubectl auth can-i patch nodes                                                       # lab 05
kubectl auth can-i patch kubevirts.kubevirt.io -n kubevirt                           # lab 06
```

You should see: a list of VMs or `No resources found`, then `yes` or `no` per `can-i` line. A `no`
on the first: ask for access to the namespace. On the others: skip labs 05 (`just drain` cordons a
node) and 06 (`just enable` patches the cluster-wide KubeVirt CR), or ask for cluster-admin. The
recipes use this `KUBECONFIG`; `KUBEV_KUBECONFIG` overrides it for the labs only.

## How `just` Works

Labs 02, 04, 05 and 06 come with a `Justfile`, a list of recipes: the lab's commands, with checks.
Run `just` alone in the lab's folder to list them, and `just <recipe>` to run one, e.g.
`just status`. A recipe that takes arguments shows them in the list, e.g. `clone source target`.

The lab recipes read these variables (the setup folders outside `labs/` have their own). Set one to
change its default, e.g. `KUBEV_NAMESPACE=my-namespace just status`:

| Variable            | Default                                         | What it sets                                                | Labs           |
|---------------------|-------------------------------------------------|-------------------------------------------------------------|----------------|
| `KUBEV_KUBECONFIG`  | your `KUBECONFIG`, else `~/.kube/config`        | the cluster                                                 | 02, 04, 05, 06 |
| `KUBEV_NAMESPACE`   | `kubermatic-virtualization`                     | the namespace of the lab VMs                                | 02, 04, 05, 06 |
| `KUBEV_NETWORK`     | `kubermatic-virtualization-tenant-subnet-01-sn` | the NAD (NetworkAttachmentDefinition) of an existing subnet | 04, 05, 06     |
| `KUBEV_BAD_NETWORK` | `kubermatic-virtualization-tenant-subnet-02-sn` | a NAD that must not exist                                   | 04             |
| `LAB_LINUX_VM`      | `lab-ubuntu`                                    | the Ubuntu lab VM                                           | 02, 05         |
| `LAB_WINDOWS_VM`    | `lab-win10`                                     | the Windows lab VM                                          | 05             |
| `HOTPLUG_VM`        | `hotplug-demo`                                  | the hotplug demo VM                                         | 06             |
| `KUBEV_DASHBOARD`   | none: `just ui` needs it                        | your dashboard URL                                          | 06             |

## Shared-Environment Rules

- Clean up after each lab (its Clean Up section), but keep `lab-ubuntu` and `lab-win10`.
- The labs name their VMs `lab-ubuntu`, `lab-win10`, `lab-ubuntu-2`, `lab-broken-net`,
  `lab-broken-disk` and `hotplug-demo`, the probe pod `lab-probe`. Sharing a namespace? Agree who
  runs which lab first.
- Labs 05 and 06 change the cluster for everyone: lab 05 cordons a node and moves the lab VMs, lab
  06 switches every VM to `LiveUpdate` until `just restore`. Ask your environment owner first.
- Hot-plug only a disk you created: the picker also lists the boot disks of running VMs, and two
  VMs writing one disk corrupt it.
- Never delete the PVC `windows-10-golden`: every Windows lab VM is cloned from it.

## Names on the Demo Environment

| What             | Name                                                             | Labs          |
|------------------|------------------------------------------------------------------|---------------|
| namespace        | `kubermatic-virtualization`                                      | 01-07         |
| VPC              | `tenant-vpc-01`                                                  | 01, 04, 05    |
| subnet           | `tenant-subnet-01` (`10.166.10.0/24`)                            | 01, 04-06     |
| the subnet's NAD | `kubermatic-virtualization-tenant-subnet-01-sn`                  | 04-06         |
| storage class    | `kubev-vms`: Longhorn, RWX, Block                                | 01-04, 06, 07 |
| Windows image    | `Windows 10 Golden Image`, backed by the PVC `windows-10-golden` | 01            |
| lab VMs          | `lab-ubuntu` (Ubuntu 24.04) and `lab-win10` (Windows 10 Pro)     | 01-03, 05     |

Next: [lab 01, Create VMs](../01-create-vms/README.md).
