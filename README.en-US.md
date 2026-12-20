🌐 [Português (pt-BR)](README.md) · **English (en-US)**

# EX288 — Hands-on lab for OpenShift 4.18

<h1 align="center">⚠️ YOU NEED AN OPENSHIFT CLUSTER ⚠️<br>OPENSHIFT LOCAL (CRC) <u>OR</u> THE RED HAT SANDBOX</h1>

> [!WARNING]
> **The Red Hat Sandbox may not let you do everything, because of its limitations.** This lab was built and validated on **CRC**, where you are the cluster administrator. **It has never been run on the Sandbox.**
>
> - **What Red Hat states** in the [Developer Sandbox FAQ](https://developers.redhat.com/developer-sandbox/faq): free access for **30 days** with a Red Hat account, and **pods are deleted after running for 12 consecutive hours** (your applications stay available; you just start a new pod).
> - **What the lab assumes and the Sandbox may not allow** (**untested**): creating many projects with fixed names (each mock exam uses 8), deploying Gitea and Nexus in the `ex288-v3-infra` project, installing the Pipelines Operator as an administrator, and having CPU, memory and disk like the enlarged CRC.
> - If your user cannot create projects (`oc auth can-i create projectrequests` answers `no`), `infra-up.sh`, `preparar-*.sh` and the mock exams **will fail**. In that case, use the Sandbox only to practice by hand the topics of the tasks that do not depend on the internal Git or Nexus, and use CRC for the infrastructure and the mock exams.
> - If you try anyway: `export ROUTE_IP=""` (uses normal DNS instead of `curl --resolve`) and check with `oc whoami --show-server` which cluster you are on before running any script.

Hands-on preparation lab for the Red Hat EX288 certification, focused on OpenShift 4.18. It includes supporting infrastructure with a private Git server (Gitea) and Nexus, build and deploy exercises, application configuration, probes, Templates, Helm and pipelines, plus mock exams with automated grading. Most of the material is written in Brazilian Portuguese; this README is the only page translated so far, and the pages it links to are in pt-BR.

> [!NOTE]
> **Validation status.** Tasks T1–T8 and mock exams A and B were actually run on the cluster in November 2026 (CRC 2.64.0, OpenShift 4.22.14, enlarged): private Gitea, Nexus, builds, Helm and Pipelines Operator 1.24.3. **Not validated:** a single timed run of the mock exams with all 8 tasks together (the grader's 100/100 came from separate runs). The status of each task is in its own `README.md`. The material targets OpenShift 4.18; on another version, check for example that the `openshift/nodejs:22-ubi9` builder exists (`oc get istag -n openshift | grep nodejs`).

## What you need

| Item | Detail |
|---|---|
| **Cluster** | **OpenShift Local (CRC)** enlarged to **6 CPUs, 16 GiB of RAM and 64 GiB of disk** (also validated with 8 CPUs and 128 GiB). With the default configuration (4 CPUs, ~11 GB of RAM, ~32 GB of disk) the node hits `DiskPressure` and the full lab does not run. Hardware requirements for your computer: [official OpenShift Local guide](https://docs.redhat.com/en/documentation/red_hat_openshift_local/2.41/html-single/getting_started_guide/index). |
| **Red Hat account** | Free. Used to download the CRC *pull secret* at <https://console.redhat.com/openshift/create/local> (keep it **outside** this repository). |
| **Workstation** | Linux, or Windows 11 with WSL (the guides describe WSL RHEL 10.2). Tools: `git`, `curl`, `podman` (rootless, used in T2), `skopeo`, `jq`, `vim`, `oc` (same version as the cluster), `helm` and `python3` (portal). Optional: `tkn`, `shellcheck`, `yamllint`, `yq`. |
| **Operators** | **OpenShift Pipelines** (required for T8 and for the T8 of the mock exams). OpenShift GitOps is optional, outside the 8 tasks. |

## Step-by-step setup

Steps 1 and 2 run on your computer (PowerShell on Windows); the others run in the Linux/WSL shell. Details and troubleshooting: [infrastructure cookbook](00-guia/cookbook-infra.md) and [WSL prerequisites](00-guia/preparar-wsl-rhel.md) (both in pt-BR).

1. **CRC** ([R1](00-guia/cookbook-infra.md#r1--crc-configurar-preparar-e-iniciar)). Set the resources **before** the first `crc start`:

   ```bash
   crc config set cpus 6
   crc config set memory 16384      # MiB
   crc config set disk-size 64      # GiB; it can only grow later
   crc setup                        # on Windows, requires PowerShell as Administrator
   crc start                        # paste the pull secret when asked
   crc console --credentials        # developer and kubeadmin passwords: screen only, do not copy to a file
   ```

2. **Network and names** (Windows + WSL only, [R2](00-guia/cookbook-infra.md#r2--windows--wsl-rede-espelhada-e-nomes)): WSL must reach `api.crc.testing` and the `*.apps-crc.testing` routes.
3. **Tools and environment check** ([prerequisites](00-guia/preparar-wsl-rhel.md)): install what the table above lists and run `bash scripts/checar-ambiente.sh` (exits non-zero if a required item is missing).
4. **Login** ([R4](00-guia/cookbook-infra.md#r4--login-e-kubeconfig-developer-e-kubeadmin-separados)): `developer` in the default kubeconfig; `kubeadmin` in a separate file, used **only** in step 5.

   ```bash
   oc login -u developer https://api.crc.testing:6443 --insecure-skip-tls-verify=true   # the password comes from the prompt; do not use -p
   export KA="$HOME/.kube/admin.kubeconfig"
   KUBECONFIG="$KA" oc login -u kubeadmin https://api.crc.testing:6443 --insecure-skip-tls-verify=true
   chmod 600 "$KA"
   ```

5. **Pipelines Operator**, as `kubeadmin` ([R5](00-guia/cookbook-infra.md#r5--openshift-pipelines-operator)):

   ```bash
   KUBECONFIG="$KA" oc apply -f apps/pipeline/operator-subscription.yaml
   until KUBECONFIG="$KA" oc get csv -n openshift-operators --no-headers 2>/dev/null | grep -q 'openshift-pipelines-operator-rh.*Succeeded'; do sleep 10; done
   ```

6. **Private Git and Nexus**, as **`developer`** ([R7](00-guia/cookbook-infra.md#r7--git-interno-gitea-e-nexus)): whoever creates the project owns it; a project created by `kubeadmin` is invisible to `developer`.

   ```bash
   bash scripts/infra-up.sh
   ```

   - Nexus Community requires accepting the [Sonatype EULA](https://links.sonatype.com/products/nxrm/ce-eula). The script **does not accept it for you**: if you agree, run `NEXUS_ACCEPT_EULA=yes bash scripts/infra-up.sh`. Without the acceptance Nexus answers 403 and npm builds fail.
   - **Run it once.** Running it again re-applies the content of the five repositories with `git push --force` and erases whatever you changed in Gitea.

7. **Check the infrastructure**: `bash scripts/checar-infra.sh` (read-only; every required item should be `PASS`). Git and Nexus credentials: `bash scripts/credenciais.sh --show`.

The scripts reach the routes with `curl --resolve` (variable `ROUTE_IP`, default `127.0.0.1`). To open the routes in a browser, `bash scripts/hosts-sync.sh` **prints** the `/etc/hosts` lines; you decide whether to apply them.

## How to run the exam

Before: setup finished and `oc whoami` answering as `developer`. **Prepare** and **Clean up** change the cluster; do not restart the preparation in the middle of an exam.

### Through the portal (recommended)

```bash
bash starta-portal.sh --no-update      # open http://127.0.0.1:8765
```

Without `--no-update`, the script runs `git pull --ff-only` on the current branch before starting. The portal uses the machine's `oc` login, has **no authentication** and listens on all interfaces by default; on a network you do not trust, use `EX288_HOST=127.0.0.1 bash starta-portal.sh --no-update`.

1. Under **Simulado** (mock exam), choose **Variante A, B or C** (or **Reforço final**) and click **Preparar ambiente** (prepare). The countdown timer is **2 h** for variants A and B, **3 h** for C and **1h55** for Reforço final, and starts when the preparation finishes.
2. Solve the questions in the web console or with `oc`, reading the statement on the page itself. The checkboxes are just personal reminders and do not change the grade.
3. Click **Validar simulado** (validate): the portal runs the grader, shows the score under **Nota final** and pauses the timer. The grade is proportional to the local grader's points (70% as a pass reference, a `HYPOTHESIS`); it is not the official criterion.
4. **Limpar ambiente** (clean up) deletes the mock exam's projects (never Gitea or Nexus) and unchecks that variant's checklist; the recorded grade stays.

Under **Tarefas** (tasks), each task has prepare, validate and its own count-up timer. More details in [portal/README.md](portal/README.md) (pt-BR).

### Through the terminal

```bash
bash scripts/simulado-preparar.sh A    # A, B or C: creates the mock exam's projects and marks the start
# ... solve it reading 09-simulado/A/enunciado.md (or B, or C) and time yourself ...
bash scripts/simulado-corrigir.sh A    # score per task and total (read-only)
bash scripts/simulado-limpar.sh A      # removes the mock exam's projects
```

Through the terminal, timing is up to you; use the same as the portal: 2 h for A and B (see [09-simulado/README.md](09-simulado/README.md)) and 3 h for C. If a project disappears midway, recreate only what is missing: `SIM_ONLY="4 5" bash scripts/simulado-preparar.sh A` (task numbers; this gives their **initial** state back).

Final reinforcement (R1–R5, 1h55): `bash 11-reforco-final/preparar.sh`, `bash 11-reforco-final/validar.sh` and `bash 11-reforco-final/limpar.sh`.

## Study path

1. [Workstation and CRC prerequisites](00-guia/preparar-wsl-rhel.md) → `bash scripts/checar-ambiente.sh` · [Infrastructure cookbook: blank CRC → Pipelines, GitOps, Gitea and Nexus](00-guia/cookbook-infra.md) → `bash scripts/checar-infra.sh`
2. [Map of the 8 tasks](00-guia/mapa-8-tasks.md) · [Internal Git and Nexus](00-nexus-e-git-interno/README.md)
3. Tasks, in order: [T1 Git](01-deploy-from-git/README.md) · [T2 Dockerfile](02-deploy-from-dockerfile/README.md) · [T3 S2I](03-deploy-s2i/README.md) · [T4 ConfigMap+Secret](04-env-configmap-secret/README.md) · [T5 probes](05-probes/README.md) · [T6 templates](06-templates/README.md) · [T7 Helm](07-helm/README.md) · [T8 CI/CD](08-cicd-pipelines/README.md)
4. Mock exams: [A and B](09-simulado/README.md) (8 tasks, automatic grading) · Mock exam C (statement in [09-simulado/C/enunciado.md](09-simulado/C/enunciado.md)) · [Final reinforcement](11-reforco-final/README.md) · [Script focused on the exam report (OCP 4.18)](11-simulado-418/README.md)
5. [Exam strategy](00-guia/estrategia-de-prova.md) · [Exam day](00-guia/dia-da-prova.md) (from the official PDF V13) · [Cheatsheet](00-guia/cheatsheet.md)
6. [Appendix: objectives outside the 8 tasks](10-outros-objetivos/README.md)
7. Reference material and history: [sources](90-fontes/) · [additional documentation](00-guia/)

## Tekton reinforcement

[T8 — Maven and Triggers](08-cicd-pipelines/reforco-tekton.md), also available in the portal (T9, extra exercise). **Not validated on the cluster.**

[T8 — Maven and Nexus in the pipeline](08-cicd-pipelines/reforco-maven-nexus.md) ([solution](08-cicd-pipelines/reforco-maven-nexus-solucao.md)), in the portal as T10: Maven cannot find the dependencies, and the fix is to hand the pipeline a `settings.xml` (workspace) or the `MAVEN_MIRROR_URL` parameter of the Operator's `maven` Task. **Validated on the cluster on 2026-12-16.**

## How to use each task

Each folder has a `README.md` (what the task asks, fastest path, variations, pitfalls, where to find it in the docs), `exercicios.md` (expected result, no step-by-step) and `solucao.md` (solution). Scripts live in [scripts/](scripts/): `preparar-0N.sh` (prepare), `validar-0N.sh` (PASS/FAIL per exercise; exits non-zero if anything fails) and `limpar-0N.sh` (clean up).

```bash
bash scripts/preparar-04.sh      # creates the elm* project(s)  (T1-T3 and T8 need the infra)
# ... solve the exercises in 04-env-configmap-secret/exercicios.md ...
bash scripts/validar-04.sh
bash scripts/limpar-04.sh
bash scripts/limpar-tudo-v3.sh   # lists, asks for confirmation and removes every lab project (the infra only with --infra)
```

Use `bash scripts/x.sh` (the execute bit may not persist on `/mnt/d`). The lab's projects have **fixed names** (for example `elm`, `agate`, `crimson`, `jasper`); only the infrastructure is called `ex288-v3-infra`. The scripts refuse any other name.

| Variable | What it does |
|---|---|
| `OC=/path/to/oc` | `oc` binary to use |
| `OC_AS=developer` | impersonation, only for tests with an admin kubeconfig |
| `ROUTE_IP` | router IP for `curl --resolve` (default `127.0.0.1`; empty = normal DNS; `starta-portal.sh` uses `crc ip` when `crc` exists) |
| `EX288_PORT` · `EX288_HOST` | portal port (default `8765`) and interface (default `0.0.0.0`) |
| `NEXUS_ACCEPT_EULA=yes` | accepts the Nexus EULA in `infra-up.sh` |
| `SIM_ONLY="4 5"` | recreates only those questions in `simulado-preparar.sh` |
| `EX288_LAB_PASSWORD` | Git password in `infra-up.sh`; in `alterar-senhas.sh`, the new password for Git **and** Nexus |
| `EX288_NEXUS_PASSWORD` | Nexus password in `infra-up.sh` |

## Conventions

- Text in pt-BR; commands and YAML in English. The exercises are original and aimed at OpenShift practice. This README is also available in Portuguese ([README.md](README.md)); the rest of the material is pt-BR only for now.
- Validation status per task: `VALIDADO NO CLUSTER` (validated on the cluster) · `VALIDADO SÓ SINTAXE` (syntax only) · `NÃO VALIDADO` (not validated).
- No *pull secret*, token or kubeconfig in the material. The Git and Nexus passwords live in cluster Secrets and are read with `scripts/credenciais.sh --show`. If you do not set `EX288_LAB_PASSWORD` (Git) and `EX288_NEXUS_PASSWORD` (Nexus) before `infra-up.sh`, both use a fixed default password from the script, **for this local lab only**: set your own before running, and do not reuse that password anywhere else.
- Educational content based on public technologies and objectives of EX288 4.18. It is not official Red Hat material and contains no official exam questions.
