#!/bin/bash
# =============================================================================
# Script para demonstrar escalabilidade com KEDA
# Envia mensagens para a fila SQS e mostra o KEDA escalando os pods
# =============================================================================

set -e

# Cores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

NAMESPACE="togglemaster"

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}   Teste de Escalabilidade com KEDA    ${NC}"
echo -e "${BLUE}========================================${NC}"

# Obter IP do Load Balancer
EXTERNAL_IP=$(kubectl get svc ingress-nginx-controller -n ingress-nginx -o jsonpath='{.status.loadBalancer.ingress[0].ip}')

if [ -z "$EXTERNAL_IP" ]; then
    echo -e "${RED}Erro: IP do Load Balancer não encontrado${NC}"
    exit 1
fi

echo -e "\n${GREEN}Load Balancer IP: ${EXTERNAL_IP}${NC}"

# =============================================================================
# 1. VERIFICAR ESTADO INICIAL
# =============================================================================
echo -e "\n${YELLOW}[1/4] Estado inicial dos pods analytics-service:${NC}"
kubectl get pods -n ${NAMESPACE} -l app=analytics-service
echo ""
kubectl get scaledobject analytics-service-scaledobject -n ${NAMESPACE}

# =============================================================================
# 2. CRIAR FLAG DE TESTE (se não existir)
# =============================================================================
echo -e "\n${YELLOW}[2/4] Criando flag de teste...${NC}"

# Primeiro, precisamos de uma API key válida
API_KEY="tm_key_01f530e66663ae6ddc710e499472022f37be021c92e15e3dcfd7e188e14d6d47"

curl -s -X POST "http://${EXTERNAL_IP}/flags" \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer ${API_KEY}" \
    -d '{"name": "test-keda-scaling", "is_enabled": true}' || true

echo -e "${GREEN}✅ Flag criada${NC}"

# =============================================================================
# 3. GERAR CARGA (Enviar muitas requisições de avaliação)
# =============================================================================
echo -e "\n${YELLOW}[3/4] Gerando carga para enfileirar mensagens no SQS...${NC}"
echo "Enviando 100 requisições de avaliação..."

for i in {1..100}; do
    curl -s "http://${EXTERNAL_IP}/evaluate?user_id=user-${i}&flag_name=test-keda-scaling" > /dev/null &
done

# Aguardar requisições terminarem
wait

echo -e "${GREEN}✅ 100 requisições enviadas${NC}"

# =============================================================================
# 4. MONITORAR ESCALABILIDADE
# =============================================================================
echo -e "\n${YELLOW}[4/4] Monitorando escalabilidade do analytics-service...${NC}"
echo "Pressione Ctrl+C para parar o monitoramento"
echo ""

# Mostrar estado a cada 5 segundos
for i in {1..24}; do
    echo -e "${BLUE}--- $(date +%H:%M:%S) ---${NC}"
    
    # Mostrar pods
    echo -e "${GREEN}Pods analytics-service:${NC}"
    kubectl get pods -n ${NAMESPACE} -l app=analytics-service --no-headers | wc -l | xargs echo "Total de pods:"
    kubectl get pods -n ${NAMESPACE} -l app=analytics-service
    
    # Mostrar ScaledObject
    echo -e "\n${GREEN}KEDA ScaledObject:${NC}"
    kubectl get scaledobject analytics-service-scaledobject -n ${NAMESPACE}
    
    # Mostrar HPA do evaluation-service
    echo -e "\n${GREEN}HPA evaluation-service:${NC}"
    kubectl get hpa evaluation-service-hpa -n ${NAMESPACE}
    
    echo ""
    sleep 5
done

echo -e "\n${BLUE}========================================${NC}"
echo -e "${GREEN}   Monitoramento finalizado            ${NC}"
echo -e "${BLUE}========================================${NC}"
