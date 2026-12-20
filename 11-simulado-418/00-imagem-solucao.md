[← enunciado](00-imagem.md) | [índice](../README.md)

# T0 — Solução

> **Status:** `NÃO VALIDADO NO CLUSTER`. O bloco de resolução abaixo foi executado literalmente, de ponta a ponta, contra um `oc` de teste, sem cluster: `oc create deployment`, `oc create configmap` e `oc set volume` foram renderizados pelo `oc` real (4.22.14); `oc expose` (Service e Route) e `oc rollout status` foram emulados, porque não funcionam sem servidor. Nada foi criado em nenhum cluster. A prova de verdade é a **Conferência** no fim, no seu CRC.

Projeto: `agate`. Preparação: `bash scripts/preparar-00-imagem.sh`.

## Resolução

```bash
oc project agate

# 1) Deployment direto da imagem pronta: 2 réplicas, porta 8080, sem build
oc create deployment image-app \
  --image=registry.access.redhat.com/ubi9/httpd-24:latest \
  --replicas=2 --port=8080

# 2) ConfigMap com o index.html (a imagem não traz nenhum no DocumentRoot)
oc create configmap image-app-content \
  --from-literal=index.html='<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>image-app</title></head><body><h1>T0 - imagem pronta</h1></body></html>'

# 3) Monta só a chave index.html como ARQUIVO em /var/www/html/index.html
oc set volume deployment/image-app --add --name=content --type=configmap \
  --configmap-name=image-app-content \
  --mount-path=/var/www/html/index.html --sub-path=index.html

# 4) Service (porta 8080 -> 8080) e Route HTTP, ambos chamados image-app
oc expose deployment image-app --port=8080 --target-port=8080
oc expose service image-app

# 5) Espera as 2 réplicas ficarem prontas
oc rollout status deployment/image-app
```

## Conferência

O teste do enunciado, e depois o validador do repositório:

```bash
HOST=$(oc get route image-app -n agate -o jsonpath='{.spec.host}')
curl -sS -o /dev/null -w '%{http_code}\n' "http://$HOST/"                          # 200
oc get deployment image-app -n agate -o jsonpath='{.status.readyReplicas}'; echo   # 2
```

```bash
bash scripts/validar-00-imagem.sh
```

## Por que cada passo

- **Imagem direto, sem build:** `oc create deployment --image` não cria BuildConfig nem ImageStream. O validador exige a imagem `registry.access.redhat.com/ubi9/httpd-24:latest` (ou o mesmo repositório fixado por `@sha256:`) e nenhum BuildConfig `image-app`.
- **Service e Route não vêm de graça:** `oc create deployment` só cria o Deployment. `oc expose deployment` cria o Service (o seletor sai do próprio Deployment) e `oc expose service` cria a Route HTTP, sem TLS.
- **`--target-port=8080` explícito:** o validador confere `port` e `targetPort` em 8080. O padrão já seria esse, mas escrever evita depender dele.
- **HTTP 403 sem o `index.html`:** a imagem não traz página no DocumentRoot, então a Route responde 403 até o ConfigMap entrar.
- **`--sub-path=index.html`:** sem ele, `/var/www/html/index.html` viraria um **diretório** montado, e não o arquivo. Com ele, só essa chave aparece como arquivo e o resto do DocumentRoot fica intacto.
- **ConfigMap antes do volume, `rollout status` no fim:** `oc set volume` muda o modelo de pod e dispara um novo rollout. Com o ConfigMap já criado, os pods novos sobem com a página. O `readyReplicas = 2` do validador só vale depois desse rollout.
- **Editou o ConfigMap depois?** Um arquivo montado com `subPath` não se atualiza sozinho nos pods. Rode `oc rollout restart deployment/image-app`.

## Alternativa que o validador também aceita

`oc new-app --image=registry.access.redhat.com/ubi9/httpd-24:latest --name image-app` cria Deployment e Service, e pode resolver `:latest` para `@sha256:<digest>`; é por isso que o validador aceita as duas formas. Depois seria preciso escalar para 2 réplicas, criar a Route e montar o ConfigMap como acima. **Este caminho não foi coberto pelo teste offline**: confira o Service gerado (`oc get svc image-app -o yaml`, porta 8080 em `ports[0]`) antes de confiar nele.
