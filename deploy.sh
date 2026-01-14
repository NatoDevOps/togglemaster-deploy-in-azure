#!/bin/bash
# =============================================================================
# Script de Deploy do ToggleMaster no AKS
# =============================================================================

set -e

# Cores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}   ToggleMaster - Deploy no AKS        ${NC}"
echo -e "${BLUE}========================================${NC}"

# =============================================================================
# 1. VERIFICAÇÕES INICIAIS
# =============================================================================
echo -e "\n${YELLOW}[1/8] Verificando pré-requisitos...${NC}"

# Verificar se kubectl está instalado
if ! command -v kubectl &> /dev/null; then
    echo -e "${RED}kubectl não encontrado. Instale-o primeiro.${NC}"
    exit 1
fi

# Verificar se helm está instalado
if ! command -v helm &> /dev/null; then
    echo -e "${RED}helm não encontrado. Instale-o primeiro.${NC}"
    exit 1
fi

# Verificar conexão com o cluster
if ! kubectl cluster-info &> /dev/null; then
    echo -e "${RED}Não foi possível conectar ao cluster Kubernetes.${NC}"
    echo -e "${YELLOW}Execute: az aks get-credentials --resource-group SEU_RG --name SEU_AKS${NC}"
    exit 1
fi

echo -e "${GREEN}✅ Pré-requisitos OK${NC}"

# =============================================================================
# 2. INSTALAR NGINX INGRESS CONTROLLER
# =============================================================================
echo -e "\n${YELLOW}[2/8] Instalando Nginx Ingress Controller...${NC}"

# Adicionar repositório do ingress-nginx
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo update

# Instalar ou atualizar o ingress-nginx
helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
    --namespace ingress-nginx \
    --create-namespace \
    --set controller.service.annotations."service\.beta\.kubernetes\.io/azure-load-balancer-health-probe-request-path"=/healthz \
    --set controller.service.externalTrafficPolicy=Local \
    --wait

echo -e "${GREEN}✅ Nginx Ingress Controller instalado${NC}"

# =============================================================================
# 3. INSTALAR METRICS SERVER (se não existir)
# =============================================================================
echo -e "\n${YELLOW}[3/8] Verificando Metrics Server...${NC}"

if kubectl get deployment metrics-server -n kube-system &> /dev/null; then
    echo -e "${GREEN}✅ Metrics Server já está instalado${NC}"
else
    echo "Instalando Metrics Server..."
    kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
    echo -e "${GREEN}✅ Metrics Server instalado${NC}"
fi

# =============================================================================
# 4. INSTALAR KEDA
# =============================================================================
echo -e "\n${YELLOW}[4/8] Instalando KEDA...${NC}"

# Adicionar repositório do KEDA
helm repo add kedacore https://kedacore.github.io/charts
helm repo update

# Instalar ou atualizar o KEDA
helm upgrade --install keda kedacore/keda \
    --namespace keda \
    --create-namespace \
    --wait

echo -e "${GREEN}✅ KEDA instalado${NC}"

# =============================================================================
# 5. CRIAR NAMESPACE E APLICAR CONFIGURAÇÕES BASE
# =============================================================================
echo -e "\n${YELLOW}[5/8] Criando namespace e configurações...${NC}"

kubectl apply -f 00-namespace.yaml
kubectl apply -f 01-secrets.yaml
kubectl apply -f 02-configmaps.yaml

echo -e "${GREEN}✅ Namespace e configurações criados${NC}"

# =============================================================================
# 6. DEPLOY DOS BANCOS DE DADOS E INFRAESTRUTURA
# =============================================================================
echo -e "\n${YELLOW}[6/8] Deploying infraestrutura (PostgreSQL, Redis, LocalStack)...${NC}"

kubectl apply -f 03-postgres-deployments.yaml
kubectl apply -f 04-redis-deployment.yaml
kubectl apply -f 05-localstack-deployment.yaml

echo "Aguardando pods de infraestrutura ficarem prontos..."
kubectl wait --for=condition=ready pod -l app=postgres-auth -n togglemaster --timeout=120s
kubectl wait --for=condition=ready pod -l app=postgres-flag -n togglemaster --timeout=120s
kubectl wait --for=condition=ready pod -l app=postgres-targeting -n togglemaster --timeout=120s
kubectl wait --for=condition=ready pod -l app=redis-cache -n togglemaster --timeout=120s
kubectl wait --for=condition=ready pod -l app=localstack -n togglemaster --timeout=120s

echo -e "${GREEN}✅ Infraestrutura pronta${NC}"

# =============================================================================
# 7. DEPLOY DOS MICROSSERVIÇOS
# =============================================================================
echo -e "\n${YELLOW}[7/8] Deploying microsserviços...${NC}"

kubectl apply -f 06-app-deployments.yaml

echo "Aguardando pods de aplicação ficarem prontos..."
kubectl wait --for=condition=ready pod -l app=auth-service -n togglemaster --timeout=120s
kubectl wait --for=condition=ready pod -l app=flag-service -n togglemaster --timeout=120s
kubectl wait --for=condition=ready pod -l app=targeting-service -n togglemaster --timeout=120s
kubectl wait --for=condition=ready pod -l app=evaluation-service -n togglemaster --timeout=120s
kubectl wait --for=condition=ready pod -l app=analytics-service -n togglemaster --timeout=180s

echo -e "${GREEN}✅ Microsserviços prontos${NC}"

# =============================================================================
# 8. CONFIGURAR INGRESS, HPA E KEDA
# =============================================================================
echo -e "\n${YELLOW}[8/8] Configurando Ingress, HPA e KEDA...${NC}"

kubectl apply -f 07-ingress.yaml
kubectl apply -f 08-hpa.yaml
kubectl apply -f 09-keda-scaledobject.yaml

echo -e "${GREEN}✅ Ingress, HPA e KEDA configurados${NC}"

# =============================================================================
# RESUMO FINAL
# =============================================================================
echo -e "\n${BLUE}========================================${NC}"
echo -e "${GREEN}   🎉 Deploy concluído com sucesso!    ${NC}"
echo -e "${BLUE}========================================${NC}"

# Obter IP do Load Balancer
echo -e "\n${YELLOW}Aguardando IP externo do Load Balancer...${NC}"
sleep 10

EXTERNAL_IP=$(kubectl get svc ingress-nginx-controller -n ingress-nginx -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo "Pendente")

echo -e "\n${GREEN}📍 Informações do Cluster:${NC}"
echo "----------------------------------------"
kubectl get pods -n togglemaster
echo ""
echo -e "${GREEN}📍 Serviços:${NC}"
kubectl get svc -n togglemaster
echo ""
echo -e "${GREEN}📍 Ingress:${NC}"
kubectl get ingress -n togglemaster
echo ""
echo -e "${GREEN}📍 HPA:${NC}"
kubectl get hpa -n togglemaster
echo ""
echo -e "${GREEN}📍 KEDA ScaledObjects:${NC}"
kubectl get scaledobject -n togglemaster

echo -e "\n${BLUE}========================================${NC}"
echo -e "${GREEN}   🌐 Endpoints disponíveis:           ${NC}"
echo -e "${BLUE}========================================${NC}"
echo -e "Load Balancer IP: ${YELLOW}${EXTERNAL_IP}${NC}"
echo ""
echo "Testar endpoints:"
echo "  curl http://${EXTERNAL_IP}/auth/health"
echo "  curl http://${EXTERNAL_IP}/flags/health"
echo "  curl http://${EXTERNAL_IP}/rules/health"
echo "  curl http://${EXTERNAL_IP}/evaluate?user_id=123&flag_name=test"
echo "  curl http://${EXTERNAL_IP}/analytics/health"
echo ""
echo -e "${YELLOW}Nota: O IP pode levar alguns minutos para ser provisionado.${NC}"
