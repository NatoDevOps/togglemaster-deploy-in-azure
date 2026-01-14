#!/bin/bash
# =============================================================================
# Script para Build e Push das imagens para o Azure Container Registry
# =============================================================================

set -e

ACR_NAME="togglemaster"
ACR_URL="${ACR_NAME}.azurecr.io"

# Cores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}   Build e Push para ACR: ${ACR_NAME}  ${NC}"
echo -e "${BLUE}========================================${NC}"

# =============================================================================
# 1. LOGIN NO ACR
# =============================================================================
echo -e "\n${YELLOW}[1/4] Fazendo login no ACR...${NC}"
az acr login --name ${ACR_NAME}
echo -e "${GREEN}✅ Login realizado${NC}"

# =============================================================================
# 2. BUILD DAS IMAGENS
# =============================================================================
echo -e "\n${YELLOW}[2/4] Construindo imagens Docker...${NC}"

cd ~/togglemaster

echo "Building auth-service..."
docker build -t ${ACR_URL}/auth-service:latest -f auth-service/auth-service.Dockerfile auth-service/

echo "Building flag-service..."
docker build -t ${ACR_URL}/flag-service:latest -f flag-service/flag-service.Dockerfile flag-service/

echo "Building targeting-service..."
docker build -t ${ACR_URL}/targeting-service:latest -f targeting-service/targeting-service.Dockerfile targeting-service/

echo "Building evaluation-service..."
docker build -t ${ACR_URL}/evaluation-service:latest -f evaluation-service/evaluation-service.Dockerfile evaluation-service/

echo "Building analytics-service..."
docker build -t ${ACR_URL}/analytics-service:latest -f analytics-service/analytics-service.Dockerfile analytics-service/

echo -e "${GREEN}✅ Todas as imagens construídas${NC}"

# =============================================================================
# 3. PUSH PARA O ACR
# =============================================================================
echo -e "\n${YELLOW}[3/4] Enviando imagens para o ACR...${NC}"

docker push ${ACR_URL}/auth-service:latest
docker push ${ACR_URL}/flag-service:latest
docker push ${ACR_URL}/targeting-service:latest
docker push ${ACR_URL}/evaluation-service:latest
docker push ${ACR_URL}/analytics-service:latest

echo -e "${GREEN}✅ Todas as imagens enviadas para o ACR${NC}"

# =============================================================================
# 4. VERIFICAR IMAGENS NO ACR
# =============================================================================
echo -e "\n${YELLOW}[4/4] Verificando imagens no ACR...${NC}"

echo -e "\n${GREEN}Imagens disponíveis no ACR:${NC}"
az acr repository list --name ${ACR_NAME} --output table

echo -e "\n${BLUE}========================================${NC}"
echo -e "${GREEN}   🎉 Build e Push concluídos!         ${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo "Próximo passo: Execute o deploy no AKS"
echo "  cd k8s && chmod +x deploy.sh && ./deploy.sh"
