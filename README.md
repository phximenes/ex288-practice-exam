🌐 **Português (pt-BR)** · [English (en-US)](README.en-US.md)

# EX288 — Laboratório prático para OpenShift 4.18

<h1 align="center">⚠️ É NECESSÁRIO TER UM CLUSTER OPENSHIFT ⚠️<br>OPENSHIFT LOCAL (CRC) <u>OU</u> SANDBOX DA RED HAT</h1>

> [!WARNING]
> **O Sandbox da Red Hat pode não permitir fazer tudo, por causa das limitações dele.** Este laboratório foi montado e validado no **CRC**, onde você é administrador do cluster. **Nunca foi executado no Sandbox.**
>
> - **O que a Red Hat informa** no [FAQ do Developer Sandbox](https://developers.redhat.com/developer-sandbox/faq): acesso gratuito por **30 dias**, com conta Red Hat, e **pods apagados depois de 12 horas seguidas** de execução (as aplicações continuam; basta subir o pod de novo).
> - **O que o laboratório assume e o Sandbox pode não permitir** (**não testado**): criar vários projetos com nomes fixos (cada simulado usa 8), subir o Gitea e o Nexus no projeto `ex288-v3-infra`, instalar o Pipelines Operator como administrador e contar com CPU, memória e disco como os do CRC ampliado.
> - Se o seu usuário não puder criar projetos (`oc auth can-i create projectrequests` responde `no`), `infra-up.sh`, `preparar-*.sh` e os simulados **vão falhar**. Nesse caso, use o Sandbox só para praticar à mão os assuntos das tasks que não dependem do Git interno nem do Nexus, e use o CRC para a infraestrutura e os simulados.
> - Se for tentar mesmo assim: `export ROUTE_IP=""` (usa o DNS normal em vez de `curl --resolve`) e confira com `oc whoami --show-server` em qual cluster você está antes de rodar qualquer script.

Laboratório prático de preparação para a certificação Red Hat EX288, com foco no OpenShift 4.18. Inclui infraestrutura de apoio com Git privado (Gitea) e Nexus, exercícios de build e deploy, configuração de aplicações, probes, Templates, Helm e pipelines, além de simulados com validação automatizada.

> [!NOTE]
> **Status de validação.** T1–T8 e os simulados A e B foram executados de verdade no cluster em novembro de 2026 (CRC 2.64.0, OpenShift 4.22.14, ampliado): Gitea privado, Nexus, builds, Helm e Pipelines Operator 1.24.3. **Não validado:** uma execução única e cronometrada dos simulados com as 8 tasks juntas (o 100/100 do corretor veio de rodadas separadas). O estado de cada task está no `README.md` dela. O material mira o OpenShift 4.18; em outra versão, confira por exemplo se o builder `openshift/nodejs:22-ubi9` existe (`oc get istag -n openshift | grep nodejs`).

## O que você precisa

| Item | Detalhe |
|---|---|
| **Cluster** | **OpenShift Local (CRC)** ampliado para **6 CPUs, 16 GiB de RAM e 64 GiB de disco** (validado também com 8 CPUs e 128 GiB). Com a configuração padrão (4 CPUs, ~11 GB de RAM, ~32 GB de disco) o nó entra em `DiskPressure` e o laboratório completo não roda. Requisitos de hardware do computador: [guia oficial do OpenShift Local](https://docs.redhat.com/en/documentation/red_hat_openshift_local/2.41/html-single/getting_started_guide/index). |
| **Conta Red Hat** | Gratuita. Serve para baixar o *pull secret* do CRC em <https://console.redhat.com/openshift/create/local> (guarde-o **fora** deste repositório). |
| **Estação de trabalho** | Linux, ou Windows 11 com WSL (os guias descrevem o WSL RHEL 10.2). Ferramentas: `git`, `curl`, `podman` (rootless, usado na T2), `skopeo`, `jq`, `vim`, `oc` (da mesma versão do cluster), `helm` e `python3` (portal). Opcionais: `tkn`, `shellcheck`, `yamllint`, `yq`. |
| **Operators** | **OpenShift Pipelines** (obrigatório para a T8 e para a T8 dos simulados). OpenShift GitOps é opcional, fora das 8 tasks. |

## Setup passo a passo

Os passos 1 e 2 rodam no computador (PowerShell no Windows); os demais, no shell Linux/WSL. Detalhes e diagnóstico: [cookbook da infraestrutura](00-guia/cookbook-infra.md) e [pré-requisitos do WSL](00-guia/preparar-wsl-rhel.md).

1. **CRC** ([R1](00-guia/cookbook-infra.md#r1--crc-configurar-preparar-e-iniciar)). Configure os recursos **antes** do primeiro `crc start`:

   ```bash
   crc config set cpus 6
   crc config set memory 16384      # MiB
   crc config set disk-size 64      # GiB; só cresce depois
   crc setup                        # no Windows, exige PowerShell como Administrador
   crc start                        # cola o pull secret quando pedir
   crc console --credentials        # senhas de developer e kubeadmin: só na tela, não copie para arquivo
   ```

2. **Rede e nomes** (só no Windows + WSL, [R2](00-guia/cookbook-infra.md#r2--windows--wsl-rede-espelhada-e-nomes)): o WSL precisa alcançar `api.crc.testing` e as rotas `*.apps-crc.testing`.
3. **Ferramentas e conferência do ambiente** ([pré-requisitos](00-guia/preparar-wsl-rhel.md)): instale o que a tabela acima lista e rode `bash scripts/checar-ambiente.sh` (sai com código diferente de 0 se faltar algo obrigatório).
4. **Login** ([R4](00-guia/cookbook-infra.md#r4--login-e-kubeconfig-developer-e-kubeadmin-separados)): `developer` no kubeconfig padrão; `kubeadmin` em arquivo separado, usado **só** no passo 5.

   ```bash
   oc login -u developer https://api.crc.testing:6443 --insecure-skip-tls-verify=true   # a senha vem do prompt; não use -p
   export KA="$HOME/.kube/admin.kubeconfig"
   KUBECONFIG="$KA" oc login -u kubeadmin https://api.crc.testing:6443 --insecure-skip-tls-verify=true
   chmod 600 "$KA"
   ```

5. **Pipelines Operator**, como `kubeadmin` ([R5](00-guia/cookbook-infra.md#r5--openshift-pipelines-operator)):

   ```bash
   KUBECONFIG="$KA" oc apply -f apps/pipeline/operator-subscription.yaml
   until KUBECONFIG="$KA" oc get csv -n openshift-operators --no-headers 2>/dev/null | grep -q 'openshift-pipelines-operator-rh.*Succeeded'; do sleep 10; done
   ```

6. **Git privado e Nexus**, como **`developer`** ([R7](00-guia/cookbook-infra.md#r7--git-interno-gitea-e-nexus)): quem cria o projeto é o dono; um projeto criado pelo `kubeadmin` fica invisível ao `developer`.

   ```bash
   bash scripts/infra-up.sh
   ```

   - O Nexus Community exige aceitar o [EULA da Sonatype](https://links.sonatype.com/products/nxrm/ce-eula). O script **não aceita por você**: se concordar, rode `NEXUS_ACCEPT_EULA=yes bash scripts/infra-up.sh`. Sem o aceite o Nexus responde 403 e os builds com npm falham.
   - **Rode uma vez.** Rodar de novo reaplica o conteúdo dos cinco repositórios com `git push --force` e apaga o que você tiver mudado no Gitea.

7. **Conferir a infraestrutura**: `bash scripts/checar-infra.sh` (somente leitura; tudo obrigatório deve dar `PASS`). Credenciais do Git e do Nexus: `bash scripts/credenciais.sh --show`.

Os scripts acessam as rotas com `curl --resolve` (variável `ROUTE_IP`, padrão `127.0.0.1`). Para abrir as rotas no navegador, `bash scripts/hosts-sync.sh` **imprime** as linhas de `/etc/hosts`; você decide se aplica.

## Como rodar o exame

Antes: setup concluído e `oc whoami` respondendo como `developer`. **Preparar** e **Limpar** alteram o cluster; não reinicie a preparação no meio da prova.

### Pelo portal (recomendado)

```bash
bash starta-portal.sh --no-update      # abra http://127.0.0.1:8765
```

Sem `--no-update`, o script faz `git pull --ff-only` na branch atual antes de subir. O portal usa o login `oc` da máquina, **não tem autenticação** e escuta em todas as interfaces por padrão; em rede que não seja de confiança use `EX288_HOST=127.0.0.1 bash starta-portal.sh --no-update`.

1. Em **Simulado**, escolha a **Variante A, B ou C** (ou o **Reforço final**) e clique em **Preparar ambiente**. O cronômetro regressivo é de **2 h** nas variantes A e B, **3 h** na C e **1h55** no Reforço final, e começa quando a preparação termina.
2. Resolva as questões pelo console web ou pelo `oc`, lendo o enunciado na própria página. Os checkboxes são só lembretes pessoais e não alteram a nota.
3. Clique em **Validar simulado**: o portal roda o corretor, mostra a pontuação em **Nota final** e pausa o cronômetro. A nota é proporcional aos pontos do validador local (referência de 70% para aprovação, `HIPÓTESE`), não é o critério oficial.
4. **Limpar ambiente** exclui os projetos do simulado (nunca o Gitea nem o Nexus) e desmarca o checklist da variante; a nota registrada continua.

Em **Tarefas**, cada task tem preparar, validar e um cronômetro progressivo próprio. Mais detalhes em [portal/README.md](portal/README.md).

### Pelo terminal

```bash
bash scripts/simulado-preparar.sh A    # A, B ou C: cria os projetos do simulado e marca o início
# ... resolva lendo 09-simulado/A/enunciado.md (ou B, ou C) e cronometre você mesmo ...
bash scripts/simulado-corrigir.sh A    # pontuação por task e total (somente leitura)
bash scripts/simulado-limpar.sh A      # remove os projetos do simulado
```

Pelo terminal o tempo é por sua conta; use os mesmos do portal: 2 h para A e B (veja o [09-simulado/README.md](09-simulado/README.md)) e 3 h para C. Se um projeto sumir no meio, recrie só o que faltou: `SIM_ONLY="4 5" bash scripts/simulado-preparar.sh A` (números das tasks; devolve o estado **inicial** delas).

Reforço final (R1–R5, 1h55): `bash 11-reforco-final/preparar.sh`, `bash 11-reforco-final/validar.sh` e `bash 11-reforco-final/limpar.sh`.

## Trilha

1. [Pré-requisitos da workstation e do CRC](00-guia/preparar-wsl-rhel.md) → `bash scripts/checar-ambiente.sh` · [Cookbook da infraestrutura: CRC zerado → Pipelines, GitOps, Gitea e Nexus](00-guia/cookbook-infra.md) → `bash scripts/checar-infra.sh`
2. [Mapa das 8 tasks](00-guia/mapa-8-tasks.md) · [Git interno e Nexus](00-nexus-e-git-interno/README.md)
3. Tasks, na ordem: [T1 Git](01-deploy-from-git/README.md) · [T2 Dockerfile](02-deploy-from-dockerfile/README.md) · [T3 S2I](03-deploy-s2i/README.md) · [T4 ConfigMap+Secret](04-env-configmap-secret/README.md) · [T5 probes](05-probes/README.md) · [T6 templates](06-templates/README.md) · [T7 Helm](07-helm/README.md) · [T8 CI/CD](08-cicd-pipelines/README.md)
4. Simulados: [A e B](09-simulado/README.md) (8 tasks, correção automática) · Simulado C (enunciado em [09-simulado/C/enunciado.md](09-simulado/C/enunciado.md)) · [Reforço final](11-reforco-final/README.md) · [Roteiro focado no relato (OCP 4.18)](11-simulado-418/README.md)
5. [Estratégia de prova](00-guia/estrategia-de-prova.md) · [Dia da prova](00-guia/dia-da-prova.md) (do PDF oficial V13) · [Cheatsheet](00-guia/cheatsheet.md)
6. [Anexo: objetivos fora das 8 tasks](10-outros-objetivos/README.md)
7. Material de referência e histórico: [fontes](90-fontes/) · [documentação complementar](00-guia/)

## Reforço Tekton

[T8 — Maven e Triggers](08-cicd-pipelines/reforco-tekton.md), disponível também no portal (T9, exercício adicional). **Não validado no cluster.**

[T8 — Maven e Nexus no pipeline](08-cicd-pipelines/reforco-maven-nexus.md) ([solução](08-cicd-pipelines/reforco-maven-nexus-solucao.md)), no portal como T10: o Maven não encontra as dependências e a correção é entregar ao pipeline um `settings.xml` (workspace) ou o parâmetro `MAVEN_MIRROR_URL` da Task `maven` do Operator. **Validado no cluster em 2026-12-16.**

## Como usar cada task

Cada pasta tem `README.md` (o que a task pede, caminho mais rápido, variações, armadilhas, onde achar na doc), `exercicios.md` (resultado esperado, sem passo a passo) e `solucao.md`. Scripts em [scripts/](scripts/): `preparar-0N.sh`, `validar-0N.sh` (PASS/FAIL por exercício; sai ≠ 0 se algo falhar) e `limpar-0N.sh`.

```bash
bash scripts/preparar-04.sh      # cria o(s) projeto(s) elm*  (T1-T3 e T8 exigem a infra)
# ... resolva os exercicios de 04-env-configmap-secret/exercicios.md ...
bash scripts/validar-04.sh
bash scripts/limpar-04.sh
bash scripts/limpar-tudo-v3.sh   # lista, pede confirmacao e remove todos os projetos do lab (a infra so com --infra)
```

Use `bash scripts/x.sh` (o bit de execução pode não persistir em `/mnt/d`). Os projetos do lab têm **nomes fixos** (por exemplo `elm`, `agate`, `crimson`, `jasper`); só a infraestrutura se chama `ex288-v3-infra`. Os scripts recusam qualquer outro nome.

| Variável | Para que serve |
|---|---|
| `OC=/caminho/oc` | binário do `oc` a usar |
| `OC_AS=developer` | impersonação, só para testes com kubeconfig admin |
| `ROUTE_IP` | IP do roteador para o `curl --resolve` (padrão `127.0.0.1`; vazio = DNS normal; o `starta-portal.sh` usa `crc ip` quando o `crc` existe) |
| `EX288_PORT` · `EX288_HOST` | porta (padrão `8765`) e interface do portal (padrão `0.0.0.0`) |
| `NEXUS_ACCEPT_EULA=yes` | aceita o EULA do Nexus no `infra-up.sh` |
| `SIM_ONLY="4 5"` | recria só essas questões no `simulado-preparar.sh` |
| `EX288_LAB_PASSWORD` | senha do Git no `infra-up.sh`; no `alterar-senhas.sh`, a senha nova do Git **e** do Nexus |
| `EX288_NEXUS_PASSWORD` | senha do Nexus no `infra-up.sh` |

## Convenções

- Texto em pt-BR; comandos e YAML em inglês. Os exercícios são autorais e voltados à prática em OpenShift. Este README também existe em inglês ([README.en-US.md](README.en-US.md)); o restante do material está só em pt-BR por enquanto.
- Status de validação por task: `VALIDADO NO CLUSTER` · `VALIDADO SÓ SINTAXE` · `NÃO VALIDADO`.
- Nenhum *pull secret*, token ou kubeconfig no material. As senhas do Git e do Nexus ficam em Secrets do cluster e são lidas com `scripts/credenciais.sh --show`. Se você não definir `EX288_LAB_PASSWORD` (Git) e `EX288_NEXUS_PASSWORD` (Nexus) antes do `infra-up.sh`, as duas usam uma senha padrão fixa no script, **só para este laboratório local**: defina as suas antes de rodar e não reutilize essa senha em outro lugar.
- Conteúdo educacional baseado em tecnologias e objetivos públicos do EX288 4.18. Não é material oficial da Red Hat nem contém questões oficiais de exame.
