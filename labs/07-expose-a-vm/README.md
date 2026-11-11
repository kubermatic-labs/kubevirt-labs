# Expose a VM

Run a web server in a VM on Kubermatic Virtualization (KubeV), reach it from inside the cluster
through a Kubernetes Service, and publish it over HTTPS with an Ingress.

**In vSphere terms:** what a load balancer or a NAT rule in front of a VM does. On KubeV, a Service
gives the VM a stable name inside the cluster, and an Ingress publishes it to the outside.

**Glossary:** [vSphere terms and their KubeV names](../glossary.md).

**At a glance:** about 20 min | needs the CLI, and for step 6 an ingress controller, cert-manager
and a DNS name, no cluster-admin | changes the cluster: yes, a VM, a Service and an Ingress until
Clean Up | Status: steps 1-5 ran on KubeV v1.3.0 on 2026-10-27; step 6 did not, as the demo
environment has no `nginx` ingress controller

## Before You Start

- `kubectl` and `virtctl`, set up in [lab 00](../00-setup/README.md). Run every command in this
  folder.
- An SSH key pair. The VM accepts only the public key in its cloud-init, so step 1 puts yours there.
- The nodes pull the disk image `quay.io/kubermatic-virt-disks/ubuntu:24.04-amd64` and the test
  image `nicolaka/netshoot:v0.13`.
- For step 6: an ingress controller with the IngressClass `nginx`, cert-manager with the
  ClusterIssuer `letsencrypt-prod`, and a DNS name that points at the ingress controller. Check with
  `kubectl get ingressclass nginx` and `kubectl get clusterissuer letsencrypt-prod`, or ask your
  environment owner.

## Steps

### 1. Add Your SSH Key

In [`00_kubevirt-vm-ubuntu-kkp-like.yaml`](00_kubevirt-vm-ubuntu-kkp-like.yaml), replace the line
that ends in `kubevirt-labs demo key` with your public key, e.g. the content of
`~/.ssh/id_ed25519.pub`. Keep the indentation.

### 2. Create the VM

```bash
kubectl apply -f 00_kubevirt-vm-ubuntu-kkp-like.yaml
kubectl -n kubermatic-virtualization get vm,vmi,pvc vm-ubuntu-22
```

The manifest creates `vm-ubuntu-22`: 2 cores, 4 GB, a 15 GB disk on `kubev-vms` imported from the
Ubuntu 24.04 image (the name is older than the image), and no network settings. Repeat the second
command until the VMI is `Running`.

You should see, after about 90 seconds (the image import, then the boot): the VM `Running` and
`READY True`, the VMI `Running` with a `172.16.x.x` IP from the pod network, and the PVC `Bound`
on `kubev-vms`. cloud-init needs about 20 seconds more before SSH answers.

### 3. Copy the Page and Start a Web Server

```bash
virtctl -n kubermatic-virtualization scp -i ~/.ssh/id_ed25519 -r ./demo-page/ root@vm/vm-ubuntu-22:/
virtctl -n kubermatic-virtualization ssh -i ~/.ssh/id_ed25519 root@vm/vm-ubuntu-22
```

`-i` is your private key. The first connection asks you to confirm the VM's host key: answer
`yes`. In the VM, start a web server on port 80 for the copied page:

```bash
python3 -m http.server 80 -d /demo-page
```

You should see: `Serving HTTP on 0.0.0.0 port 80`. Leave this session open: the web server
stops when it ends.

### 4. Reach the VM by Its IP

In a second terminal, read the VM's IP and open a shell in a test pod next to it:

```bash
kubectl -n kubermatic-virtualization get vmi vm-ubuntu-22 -o wide
kubectl -n kubermatic-virtualization run shell --rm -i --tty --pod-running-timeout 600s \
  --image nicolaka/netshoot:v0.13 -- bash
```

In the test pod, with `<vm-ip>` from the first command:

```bash
ping -c 3 <vm-ip>
curl <vm-ip>
curl demo-vm
```

You should see: `3 packets transmitted, 3 received, 0% packet loss`, the HTML of
[`demo-page/index.html`](demo-page/index.html) ("VM Test Service") for the IP, and an error for
`demo-vm`: that name needs the Service from step 5. Keep the test pod open.

### 5. Add a Service

In a third terminal, in this folder:

```bash
kubectl apply -f 20_svc.yaml
```

Back in the test pod:

```bash
curl demo-vm
curl demo-vm.kubermatic-virtualization.svc.cluster.local
```

You should see: the page twice. Leave the test pod with `exit`; `--rm` deletes it.

### 6. Publish It with an Ingress

[`30_ing.yaml`](30_ing.yaml) has the placeholder `<host>` for your DNS name:

```bash
HOST=demo-vm.example.com   # replace: a DNS name that points at your ingress controller
sed "s/<host>/$HOST/" 30_ing.yaml | kubectl apply -f -
curl http://$HOST
curl https://$HOST
```

HTTPS works once cert-manager has issued the certificate into the Secret `demo-vm-tls-secret`:
`kubectl -n kubermatic-virtualization get certificate`.

## What Happened

1. KubeVirt imported the disk into a DataVolume and booted the VM. The manifest defines no network,
   so KubeVirt attached the VM to the cluster's pod network, like a pod. cloud-init ran the script
   in the manifest at the first boot and installed your key.
2. The Service selects pods by the label `kubevirt.io/vm: vm-ubuntu-22`. The VM's template sets it,
   and KubeVirt passes it on to the virt-launcher pod, the pod that runs the VM. So the Service
   sends traffic to the VM as to any pod, under one name that stays when the VM moves or restarts.
3. The Ingress routes HTTP and HTTPS for your DNS name to the Service. cert-manager saw the
   annotation `cert-manager.io/cluster-issuer` and requested the TLS certificate.

## Key Takeaways

- A VM takes part in Kubernetes networking like a pod: the same Service and Ingress objects apply.
- The Service finds the VM through a label in the VM's template, not through its IP.
- The web server in this lab is temporary: it stops with the SSH session.

## Clean Up

```bash
kubectl -n kubermatic-virtualization delete ingress demo-vm-ingress --ignore-not-found
kubectl -n kubermatic-virtualization delete secret demo-vm-tls-secret --ignore-not-found
kubectl delete -f 20_svc.yaml -f 00_kubevirt-vm-ubuntu-kkp-like.yaml
```

The VM's disk goes with the VM.

## If It Goes Wrong

| What you see                                    | What to do                                                                                                 |
|-------------------------------------------------|------------------------------------------------------------------------------------------------------------|
| `virtctl ssh` asks for a password or is refused | check the key from step 1, then delete and recreate the VM: cloud-init adds the key only at the first boot |
| `curl <vm-ip>` is refused                       | the web server is not running: start it again (step 3)                                                     |
| `curl demo-vm` still fails after step 5         | `kubectl -n kubermatic-virtualization get endpoints demo-vm` must list the VM's IP                         |
| The Ingress gets no address, or HTTPS fails     | check the IngressClass and ClusterIssuer from Before You Start, or ask your environment owner              |

Next: [lab 08, Snapshots and rollback](../08-snapshots-and-rollback/README.md).
