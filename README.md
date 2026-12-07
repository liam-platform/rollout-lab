# Argo Rollouts traffic lab on OrbStack

This lab runs two progressive-delivery examples side by side on OrbStack Kubernetes:

- **Blue-green:** v1 remains live behind `bluegreen-active`; v2 is created behind
  `bluegreen-preview`. Promotion atomically changes the active Service selector.
- **Canary:** v1 and v2 share `canary-demo`. Without a traffic router or service mesh,
  Argo approximates weights with pod counts (one v2 pod and four v1 pods is 20%).
- **Observability:** traffic generators call the Services, each application pod exposes
  a Prometheus counter labelled with rollout and version, and Grafana graphs request
  rate and share.

The lab is intentionally ephemeral. Prometheus and Grafana do not use persistent
volumes, so resetting the cluster or deleting their namespace removes their data.

## The components and how they fit

```text
release-v2.sh
     |
     v
Rollout custom resource ---> Argo Rollouts controller
                                  |
                     creates/scales ReplicaSets and
                     changes Kubernetes Service selectors
                                  |
traffic generators ---> Services ---> v1/v2 app pods ---> /metrics
                                                       |
                                                    Prometheus
                                                       |
                                                     Grafana
```

### OrbStack Kubernetes

OrbStack provides the single local Kubernetes node and the Docker image store. The
image `rollout-demo:v1` is built locally; `imagePullPolicy: IfNotPresent` lets the node
use it without a registry.

### Argo Rollouts controller and CRD

A Kubernetes `Deployment` only knows rolling update or recreate. The Rollout CRD is
a Deployment-like desired-state object with progressive steps. The controller watches
those objects and reconciles ReplicaSets, pod counts, pause state, and Service selectors.
The kubectl plugin is only a client/viewer; it is not involved in reconciliation.

### Blue-green routing

Both `bluegreen-active` and `bluegreen-preview` start on v1. After an update, Argo
points preview at the new ReplicaSet while active stays on the old ReplicaSet. The
preview traffic generator therefore tests v2 before users see it. `promote` switches
the active selector to v2. The old ReplicaSet remains briefly for quick rollback and
then scales down.

### Canary routing before a mesh

The canary Service selects every ready pod in the rollout. Kubernetes distributes
connections across those endpoints; Argo changes how many endpoints belong to each
version. With five replicas, 20/40/60/80% map cleanly to 1/2/3/4 canary pods. This is
statistical and coarse: it cannot do exact per-request weighting, header routing,
mirroring, or sticky cohorts.

### Prometheus, Grafana, and traffic generators

The Go service increments `rollout_demo_requests_total` and exposes it at `/metrics`.
Prometheus discovers annotated pods and scrapes them. Grafana is pre-provisioned with
Prometheus plus the **Argo Rollouts Traffic Lab** dashboard. Traffic generator
Deployments ensure the graphs move even when nobody is manually calling the services.

## Run the lesson

Prerequisites are OrbStack with Kubernetes enabled, Docker, kubectl, Helm, and the
Argo Rollouts kubectl plugin.

```bash
make deploy
make status
make dashboard
```

Open <http://localhost:3000> and sign in with `admin` / `admin`.

Start v2 in another terminal:

```bash
make release-v2
make status
```

Expected state:

- Blue-green pauses with three v1 active pods and three v2 preview pods.
- Canary pauses at step 1 with four v1 pods and one v2 pod (about 20% traffic).

Promote one step at a time and watch the graph:

```bash
./scripts/promote.sh canary-demo
./scripts/promote.sh bluegreen-demo
```

The canary's timed pauses continue automatically; indefinite pauses require another
promotion. To skip all remaining pauses, use:

```bash
kubectl argo rollouts promote --full canary-demo -n rollout-demo
```

To practice failure handling:

```bash
./scripts/abort.sh canary-demo
kubectl argo rollouts undo canary-demo -n rollout-demo
```

Inspect the routing glue directly:

```bash
kubectl get services -n rollout-demo -o wide
kubectl get endpointslices -n rollout-demo
kubectl argo rollouts get rollout bluegreen-demo -n rollout-demo --watch
```

Remove only this lab with `make clean`. A full `orbctl reset -y` removes all OrbStack
Linux machines, Docker data, and Kubernetes state and should only be used when that
broader reset is intended.

## Compare with an Istio canary

Solid arrows show requests or metrics. Dashed arrows show configuration or control.
The weights illustrate the mesh canary's first pause.

```mermaid
flowchart TD
    subgraph Control["Release control"]
        CLI["Release script / promote command"] -.-> R["Kubernetes Rollout"]
        R -. "watched by" .-> A["Argo Rollouts controller"]
        A -. "scales revisions" .-> RS["ReplicaSets and app pods"]
        A -. "updates HTTP weights" .-> VS["Istio VirtualService"]
        VS -. "watched by" .-> I["Istiod"]
    end

    subgraph Traffic["Request paths during a release"]
        TG["Mesh traffic generator"] -->|"calls mesh-stable"| E["Outbound Envoy sidecar"]
        E -->|"95%"| S["mesh-stable endpoints"]
        E -->|"5%"| G["mesh-candidate endpoints"]
        S --> V1["Mesh v1 pods"]
        G --> V2["Mesh v2 pods"]
        BG["Active and preview test clients"] --> BS["bluegreen-active / bluegreen-preview"]
        BS --> BGP["Blue-green pods selected by each Service"]
        CG["Basic canary test clients"] --> CS["canary-demo Service"]
        CS --> CP["Basic canary pods selected by endpoint balancing"]
    end

    I -. "pushes route configuration" .-> E
    A -. "sets stable Service selector" .-> S
    A -. "sets candidate Service selector" .-> G
    A -. "switches Service selectors" .-> BS

    subgraph Metrics["Observability"]
        P["Prometheus"] -->|"query results"| F["Grafana dashboard"]
    end

    V1 -->|"request counters"| P
    V2 -->|"request counters"| P
    BGP -->|"request counters"| P
    CP -->|"request counters"| P
```

Run the base lab first, then install the Istio comparison on OrbStack.

```bash
make deploy-mesh
./scripts/release-v2.sh mesh-canary
kubectl argo rollouts get rollout mesh-canary --context orbstack -n rollout-demo
kubectl --context orbstack -n rollout-demo get virtualservice mesh-canary -o yaml
```

Argo pins the two Services to their respective revisions and updates the weights in
the VirtualService. Istiod distributes that route to the Envoy sidecars. The
traffic generator calls mesh-stable, and its outbound Envoy chooses the stable or
candidate destination for each HTTP request. The first pause routes 5% to one
green pod while five blue pods stay available. The next pause routes 20% to the
same one green pod. Use the Grafana Istio canary panel to compare observed shares.
Traffic that bypasses the mesh proxy does not follow these weights.

Use the combination when you need fine-grained traffic exposure, staged
releases for internal callers, or routing by cohort. A Kubernetes Service
selector switch is sufficient for the existing blue-green exercise.
