# Troubleshooting: A VM That Does Not Start

Learn where to look when a VM on Kubermatic Virtualization (KubeV) v1.3 does not start, then find
and fix the faults in two VMs that fail on purpose, one on its network and one on its storage.

**In vSphere terms:** a VM that will not power on. Instead of *Monitor > Tasks and Events*, you read
the VM's **Events** tab and its **View Conditions**.

**Glossary:** [vSphere terms and their KubeV names](../glossary.md).

**At a glance:** about 20 min | needs the dashboard and the CLI, no cluster-admin | changes the
cluster: yes, two VMs with 10 GiB disks in your namespace until you clean up

## Before You Start

- `kubectl`, `virtctl`, `jq`, `perl` and [`just`](https://github.com/casey/just), in a bash shell
  (macOS, Linux or WSL), set up in [lab 00](../00-setup/README.md).
- A KubeV cluster with the storage class (disk type) `kubev-vms` and the subnet `tenant-subnet-01`
  of the [lab VMs](../01-create-vms/README.md); its nodes pull the disk image from quay.io. No
  other VM needed: the lab creates its own two.
- The commands use your `KUBECONFIG`; set `KUBEV_KUBECONFIG` to point these labs at another file.
  Namespace and network names are variables too, see the Reference at the end.

## Steps

Two VMs do not start. Find out why.

### 1. Break Two VMs

Run this a few minutes before you start looking:

```bash
just break
```

You should see: `virtualmachine.kubevirt.io/lab-broken-net created` and the same for
`lab-broken-disk`. Each fails within 30-80 s, `lab-broken-net` only once its disk is imported.

### 2. Learn Where to Look

While you wait, learn where KubeV explains a VM. Four places are on the VM's page (open **Virtual
Machines** and click the VM), one is cluster-wide:

| Tool           | Dashboard                                   | Shows                                       |
|----------------|---------------------------------------------|---------------------------------------------|
| VM events      | VM page > **Events** tab, **Warnings only** | events of the VM, VMI, launcher pod, disks  |
| Conditions     | VM page > Events tab > **View Conditions**  | `Ready`, `DataVolumesReady`, `Synchronized` |
| Cluster events | **Observability > Events**, Warnings only   | every namespace: filter by the VM name      |
| Monitoring     | VM page > **Monitoring** tab                | what the VM was given, not what it uses     |
| Serial console | VM page > **Console** > Serial, press Enter | boot log and login prompt                   |

A VMI is the running instance of a VM, the launcher pod runs its QEMU process, and its disks are
DataVolumes, which CDI (Containerized Data Importer) fills from an image. **Monitoring** needs a
Prometheus (a metrics database) wired to the dashboard: KubeV v1.3 bundles none, and without one the
tab says "Prometheus is not available". The Kubermatic demo environment has one, and its Grafana at
<http://kubev.dc.k8c.io:3000/> shows what each VM uses (dashboards Top Consumers and VM Info) and
its serial console and events (dashboard Logs), with the dashboard's login.

The same from the CLI, with `<ns>` your namespace (`kubermatic-virtualization` by default):

```bash
kubectl -n <ns> get events --field-selector involvedObject.name=<vm>   # VM events (VM and VMI only)
kubectl -n <ns> get vmi <vm> -o jsonpath='{.status.conditions}'        # conditions
kubectl get events -A --field-selector type=Warning                   # cluster events
virtctl -n <ns> console <vm>                                          # serial console
kubectl -n <ns> logs <launcher-pod> -c guest-console-log              # needs logSerialConsole: true
just diagnose <vm>   # status, conditions, warning events of the VM, its VMI, launcher and importer pods
```

### 3. Case 1: `lab-broken-net`

**What you see:** `lab-broken-net` shows **Starting** and stays there. Its **Events** tab explains
nothing: the Warning *Import Complete* there only means the disk import finished.

**Where to look:** VM page > **Events** tab > **View Conditions**. You should see: each condition
with a status, a reason and a message. Read the ones that are `False`.

![View Conditions: Synchronized False, FailedCreate, no network attachment definition](.assets/broken-net-conditions.jpg)

CLI: `just diagnose lab-broken-net`

<details><summary>Answer</summary>

`Synchronized` is `False`, reason `FailedCreate`, *"failed to render launch manifest: failed to
locate network attachment definition
kubermatic-virtualization/kubermatic-virtualization-tenant-subnet-02-sn"*. `Ready` is `False` with
`PodNotExists`. The NIC is on subnet `...-tenant-subnet-02-sn`, which does not exist: no network
attachment definition (the object that links a NIC to a subnet) has that name.

**Fix:**

1. Click **Edit** > **Networking**. You should see: it lists the subnet as "(not available)" and
   the VPC empty.
2. Pick the VPC and the existing subnet (lab defaults: `tenant-vpc-01`, `tenant-subnet-01`), then
   **Save and restart** (the dialog names "networking"). You should see: **Running** in about
   20-30 s.

The dashboard rewrites both the network name and the Kube-OVN `logical_switch` annotation (Kube-OVN
is the network plugin behind VPCs and subnets). CLI: `just fix-net` patches those two fields and
restarts the VM.

</details>

### 4. Case 2: `lab-broken-disk`

**What you see:** `lab-broken-disk` shows **DataVolumeError**. Its disk stays `ImportInProgress`
while the importer pod (the pod that downloads the disk image) restarts.

**Where to look:** VM page > **Events** tab, toggle **Warnings only**. You should see: a Warning on
`DataVolume/lab-broken-disk-disk0`, the VM's disk. Read its reason and message.

![Events tab: ImagePullFailed, manifest unknown](.assets/broken-disk-events.jpg)

CLI: `just diagnose lab-broken-disk`, or `just status` for both VMs.

<details><summary>Answer</summary>

Warning `ImagePullFailed` on `DataVolume/lab-broken-disk-disk0`, *"... failed to pull image: reading
manifest 24.4-amd64 in quay.io/kubermatic-virt-disks/ubuntu: manifest unknown"*. The disk image tag
has a typo: `ubuntu:24.4-amd64` instead of `24.04`.

**Fix:** the dashboard cannot change a disk's source (**Disks** > **Edit** offers Bus and Boot Order
only), so run:

```bash
just fix-disk
```

It corrects the image URL in the VM's `dataVolumeTemplates` (the disk templates inside the VM) and
deletes the failed DataVolume; the VM recreates it. You should see:
`lab-broken-disk: Running after ... s`, about 1.5 min later.

</details>

## What Happened

Admission (the API server's checks when you create an object) accepted both VMs. A wrong subnet or
image tag only shows when KubeV tries to run the VM, and where it shows depends on what failed:

- **The disk:** CDI's importer pod could not pull the image and restarted. CDI records that as a
  Warning on the DataVolume, so the Events tab shows it, and the VM waits for its disk.
- **The network:** the disk imported fine, then KubeVirt could not build the launcher pod without
  its network and never created it. No pod, no event: the error exists only as the `Synchronized`
  condition, and only once the disk is imported (about 80 s).

Both VMs set `evictionStrategy: LiveMigrate`, as VMs created in the dashboard do: a node drain
(emptying a node for maintenance) moves them instead of shutting them down. See
[Live Migration, Host Maintenance and Host Failure](../05-live-migration-and-maintenance/README.md).

## Key Takeaways

- No event is not no error: when a VM hangs in **Starting**, open **View Conditions**.
- Admission accepts both VMs: a wrong subnet or image tag surfaces only at run time.
- The cluster-wide event list is noisy on a shared cluster (for example `DNSConfigForming` from
  kube-proxy, or CDI's *Import Complete* typed as Warning): filter by the VM name.
- The **Monitoring** tab shows what a VM was given, not what it uses. For utilisation and alerting,
  use Prometheus and Grafana if your environment has them.

## Clean Up

```bash
just cleanup
```

Deletes both VMs; their disks go with them. You should see: a `deleted` line per VM.

## If It Goes Wrong

| What you see                                | What to do                                     |
|---------------------------------------------|------------------------------------------------|
| `just break`: `network ... not found`       | set `KUBEV_NETWORK` to one of the names listed |
| `just break`: `network ... exists`          | pick a `KUBEV_BAD_NETWORK` that does not exist |
| `lab-broken-net` is not in **Starting** yet | wait: it fails after its disk import, ~80 s    |
| Monitoring: "Prometheus is not available"   | normal: KubeV v1.3 bundles no Prometheus       |
| a fix ends with `not Running after 5 min`   | run `just diagnose <vm>`, read the Warnings    |

Next: [lab 05, Live migration and maintenance](../05-live-migration-and-maintenance/README.md).

<details>
<summary>Reference: recipes, variables, timings, self-test</summary>

**Recipes**

```bash
just break           # check both networks, fill in both manifests, create both broken VMs
just status          # both VMs: status, failing conditions, disk phase and importer restarts
just diagnose <vm>   # status, conditions and warning events of a VM, its VMI, launcher and importer pods
just fix-net         # CLI version of the dashboard fix: NIC to the existing subnet, restart, wait
just fix-disk        # correct image URL, delete the failed disk, wait until the VM runs
just cleanup         # delete both VMs and their disks
just e2e             # break, wait for both symptoms, fix both, clean up
```

`just break` fills `${NAMESPACE}`, `${NETWORK}` and `${BAD_NETWORK}` into
[`broken-network-vm.yaml`](broken-network-vm.yaml) and [`broken-storage-vm.yaml`](broken-storage-vm.yaml)
and applies both. It stops with a hint if `KUBEV_NETWORK` does not exist (and lists the networks that
do), or if `KUBEV_BAD_NETWORK` exists, because then `lab-broken-net` would start. `just status` shows
both symptoms. `fix-net` and `fix-disk` wait up to 5 min for the VM to run.

**Variables**

| Variable            | Default                                         | Used for                      |
|---------------------|-------------------------------------------------|-------------------------------|
| `KUBEV_KUBECONFIG`  | your `KUBECONFIG`, else `~/.kube/config`        | the cluster                   |
| `KUBEV_NAMESPACE`   | `kubermatic-virtualization`                     | every recipe                  |
| `KUBEV_NETWORK`     | `kubermatic-virtualization-tenant-subnet-01-sn` | a network that exists         |
| `KUBEV_BAD_NETWORK` | `kubermatic-virtualization-tenant-subnet-02-sn` | a network that must not exist |

Both networks are NetworkAttachmentDefinitions in `KUBEV_NAMESPACE`. `KUBEV_NETWORK` is the existing
subnet's: `lab-broken-disk` uses it, and `just fix-net` moves `lab-broken-net` to it.
`lab-broken-net` points at `KUBEV_BAD_NETWORK`.

**The two cases**

Each is one manifest, fails within 30-80 s, and is fixed in the dashboard or with one recipe.

| Case          | `lab-broken-net`                                | `lab-broken-disk`                        |
|---------------|-------------------------------------------------|------------------------------------------|
| Fault         | NIC on a subnet that does not exist             | disk image tag with a typo               |
| Wrong value   | `...-tenant-subnet-02-sn`                       | `ubuntu:24.4-amd64` (typo for 24.04)     |
| Symptom       | "Starting" forever, no launcher pod             | DataVolumeError, importer pod restarting |
| Event         | **no event**                                    | `ImagePullFailed`                        |
| Shows in      | **View Conditions** only                        | Events tab                               |
| Fix           | dashboard: Edit > Networking > Save and restart | `just fix-disk`                          |
| Running after | 24 s                                            | 90-94 s                                  |

**Timings**

1. `just break`: the network case only shows once its disk is imported (~80 s).
2. Dashboard fix of `lab-broken-net`: the VM is Running 24 s after **Save and restart**.
3. `just fix-disk`: the new import takes ~76 s, and the VM is Running after 90-94 s.

**Notes**

- Both manifests set `evictionStrategy: LiveMigrate`, what dashboard-created VMs get. Left unset it
  is `None`, and a node drain shuts the VM down instead of moving it - see
  [lab 05](../05-live-migration-and-maintenance/README.md).
- With a Prometheus wired to the dashboard, the **Monitoring** tab shows allocated vCPUs and memory
  (flat) and cumulative network and storage counters: allocation, not utilisation.
- The VM's YAML dialog has an Edit button that was not tested here.
- Both manifests set `logSerialConsole: true`, which the `guest-console-log` command needs.

**Self-test**

`just e2e` creates both VMs, waits until each symptom shows, fixes both and deletes them again,
also when a step fails. Last run on kubev-dc, 2026-10-27: passed in 3 min.

```
== 2. symptoms (the network case shows after its disk import)
symptoms after 28 s (storage: ImagePullFailed) and 79 s (network: FailedCreate)
lab-broken-net: Starting
  condition Ready=False PodNotExists: virt-launcher pod has not yet been scheduled
  condition Synchronized=False FailedCreate: failed to render launch manifest: failed to locate network attachment definition kubermatic-virtualization/kubermatic-virtualization-tenant-subnet-02-sn
  disk lab-broken-net-disk0: Succeeded 100.0%
lab-broken-disk: DataVolumeError
  disk lab-broken-disk-disk0: ImportInProgress N/A, importer restarts 3
== 3. fix the network case
virtualmachine.kubevirt.io/lab-broken-net patched
VM lab-broken-net was scheduled to restart
lab-broken-net: Running after 39 s
== 4. fix the storage case
virtualmachine.kubevirt.io/lab-broken-disk patched
datavolume.cdi.kubevirt.io "lab-broken-disk-disk0" deleted from kubermatic-virtualization namespace
lab-broken-disk: Running after 89 s
== e2e passed in 3 min
```

Tested with KubeV v1.3.0, KubeVirt v1.7.4, CDI v1.65.0, Kubernetes v1.34.11, Kube-OVN v1.15.16 and
Longhorn v1.10.2.

</details>
