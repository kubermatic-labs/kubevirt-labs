# KubeOne on KubeVirt

Kubernetes clusters whose nodes are KubeVirt VMs on Kubermatic Virtualization (KubeV), built by
KubeOne: it creates the control-plane VMs itself through the machine-controller KubeVirt provider,
and each folder brings the cluster up with `just up`.

| Folder                   | Runs on                                                          | Details                                                                  |
|--------------------------|------------------------------------------------------------------|--------------------------------------------------------------------------|
| [`kubev-dc/`](kubev-dc/) | the hosted Kubermatic demo environment                           | a Kube-OVN gobetween VIP fronts the kube-apiserver; Headlamp as a web UI |
| [`edge/`](edge/)         | the portable edge stack: KubeV on a mini-PC behind an LTE router | reachable on the lab LAN through MetalLB                                 |

The edge stack's other layers, the router and the KubeV install on the mini-PC, are in
[`../kubev-setup/edge/`](../kubev-setup/edge/README.md).
