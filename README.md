# ToggleMaster - Kubernetes Deployment

## 📋 Visão Geral

Este diretório contém todos os manifestos Kubernetes para deploy do ToggleMaster no AKS (Azure Kubernetes Service).

### Arquitetura

```
                                    ┌─────────────────┐
                                    │  Nginx Ingress  │
                                    │  Load Balancer  │
                                    └────────┬────────┘
                                             │
                    ┌────────────────────────┼────────────────────────┐
                    │                        │                        │
              ┌─────▼─────┐           ┌─────▼─────┐           ┌─────▼─────┐
              │   /auth   │           │  /flags   │           │  /rules   │
              │           │           │           │           │           │
              │   auth-   │           │   flag-   │           │ targeting │
              │  service  │           │  service  │           │  service  │
              └─────┬─────┘           └─────┬─────┘           └─────┬─────┘
                    │                       │                       │
              ┌─────▼─────┐           ┌─────▼─────┐           ┌─────▼─────┐
              │ PostgreSQL│           │ PostgreSQL│           │ PostgreSQL│
              │  (auth)   │           │  (flags)  │           │(targeting)│
              └───────────┘           └───────────┘           └───────────┘

                                    ┌─────────────────┐
                                    │   /evaluate     │
                                    │                 │
                                    │  evaluation-    │◄──── HPA (CPU 70%)
                                    │    service      │
                                    └────────┬────────┘
                                             │
                    ┌────────────────────────┼────────────────────────┐
                    │                        │                        │
              ┌─────▼─────┐           ┌─────▼─────┐           ┌─────▼─────┐
              │   Redis   │           │    SQS    │           │  flag/    │
              │   Cache   │           │(LocalStack)│           │ targeting │
              └───────────┘           └─────┬─────┘           └───────────┘
                                            │
                                    ┌───────▼───────┐
                                    │  analytics-   │◄──── KEDA (SQS Queue)
                                    │    service    │
                                    └───────┬───────┘
                                            │
                                    ┌───────▼───────┐
                                    │   DynamoDB    │
                                    │  (LocalStack) │
                                    └───────────────┘
```

## 📁 Estrutura dos Arquivos

| Arquivo | Descrição |
|---------|-----------|
| `00-namespace.yaml` | Namespace `togglemaster` |
| `01-secrets.yaml` | Secrets (senhas, API keys) |
| `02-configmaps.yaml` | ConfigMaps (configs, init.sql) |
| `03-postgres-deployments.yaml` | 3 PostgreSQL (auth, flag, targeting) |
| `04-redis-deployment.yaml` | Redis Cache |
| `05-localstack-deployment.yaml` | LocalStack (SQS + DynamoDB) + Init Job |
| `06-app-deployments.yaml` | 5 Microsserviços |
| `07-ingress.yaml` | Nginx Ingress Controller |
| `08-hpa.yaml` | HPA para evaluation-service (CPU) |
| `09-keda-scaledobject.yaml` | KEDA para analytics-service (SQS) |
| `deploy.sh` | Script de deploy automatizado |
| `build-and-push.sh` | Script para build e push no ACR |
| `test-keda-scaling.sh` | Script para testar escalabilidade |

## 🚀 Passo a Passo para Deploy

### Pré-requisitos

1. **Azure CLI** instalado e autenticado
2. **kubectl** configurado para o cluster AKS
3. **Helm** instalado
4. **Docker** para build das imagens

### 1. Configurar kubectl para o AKS

```bash
az aks get-credentials --resource-group SEU_RESOURCE_GROUP --name SEU_AKS_NAME
```

### 2. Build e Push das imagens para o ACR

```bash
chmod +x build-and-push.sh
./build-and-push.sh
```

### 3. Deploy no AKS

```bash
chmod +x deploy.sh
./deploy.sh
```

O script irá:
1. ✅ Instalar Nginx Ingress Controller
2. ✅ Instalar Metrics Server (se necessário)
3. ✅ Instalar KEDA
4. ✅ Criar namespace e configurações
5. ✅ Deploy da infraestrutura (PostgreSQL, Redis, LocalStack)
6. ✅ Deploy dos microsserviços
7. ✅ Configurar Ingress, HPA e KEDA

## 🧪 Testando a Aplicação

### Obter o IP do Load Balancer

```bash
kubectl get svc ingress-nginx-controller -n ingress-nginx
```

### Testar os endpoints

```bash
EXTERNAL_IP="<IP_DO_LOAD_BALANCER>"

# Health checks
curl http://${EXTERNAL_IP}/auth/health
curl http://${EXTERNAL_IP}/flags/health
curl http://${EXTERNAL_IP}/rules/health
curl http://${EXTERNAL_IP}/evaluate/health
curl http://${EXTERNAL_IP}/analytics/health

# Criar uma flag
curl -X POST http://${EXTERNAL_IP}/flags \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer tm_key_01f530e66663ae6ddc710e499472022f37be021c92e15e3dcfd7e188e14d6d47" \
  -d '{"name": "minha-feature", "is_enabled": true}'

# Avaliar uma flag
curl "http://${EXTERNAL_IP}/evaluate?user_id=123&flag_name=minha-feature"
```

## 📈 Testando Escalabilidade

### HPA (evaluation-service)

```bash
# Gerar carga com hey ou ab
hey -n 1000 -c 50 "http://${EXTERNAL_IP}/evaluate?user_id=test&flag_name=test"

# Monitorar HPA
kubectl get hpa -n togglemaster -w
```

### KEDA (analytics-service)

```bash
# Executar script de teste
chmod +x test-keda-scaling.sh
./test-keda-scaling.sh

# Ou monitorar manualmente
kubectl get scaledobject -n togglemaster -w
kubectl get pods -n togglemaster -l app=analytics-service -w
```

## 🔍 Comandos Úteis

```bash
# Ver todos os pods
kubectl get pods -n togglemaster

# Ver logs de um serviço
kubectl logs -f deployment/evaluation-service -n togglemaster

# Ver eventos
kubectl get events -n togglemaster --sort-by='.lastTimestamp'

# Ver HPA
kubectl get hpa -n togglemaster

# Ver KEDA ScaledObjects
kubectl get scaledobject -n togglemaster

# Descrever um pod com problemas
kubectl describe pod <POD_NAME> -n togglemaster

# Entrar em um pod
kubectl exec -it <POD_NAME> -n togglemaster -- /bin/sh
```

## 🗑️ Limpeza

Para remover todos os recursos:

```bash
kubectl delete namespace togglemaster
helm uninstall keda -n keda
helm uninstall ingress-nginx -n ingress-nginx
```

## 📊 Entregáveis do Tech Challenge

Este deploy atende os seguintes requisitos:

- ✅ **Docker Compose** funcionando localmente (5 apps + 4 DBs)
- ✅ **Cluster Kubernetes** provisionado (AKS)
- ✅ **5 microsserviços** rodando como Pods
- ✅ **Nginx Ingress** funcionando com Load Balancer
- ✅ **HPA** para evaluation-service (CPU 70%)
- ✅ **KEDA** para analytics-service (SQS Queue Depth)
- ✅ **Secrets** em base64
- ✅ **ConfigMaps** para configurações
- ✅ **Requests e Limits** em todos os Deployments
- ✅ **Readiness e Liveness Probes** em todos os containers
- ✅ **Namespaces** separando a aplicação

## 🏗️ Diferença dos 3 Data Stores

| Data Store | Serviço | Propósito |
|------------|---------|-----------|
| **PostgreSQL (RDS)** | auth, flag, targeting | Dados relacionais, ACID, persistência |
| **Redis (ElastiCache)** | evaluation-service | Cache de alta velocidade, TTL curto |
| **DynamoDB** | analytics-service | Dados de eventos, alta escrita, NoSQL |
