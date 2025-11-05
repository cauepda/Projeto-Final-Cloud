#!/bin/bash

# Script principal de deploy completo
set -e

echo "🚀 Iniciando deploy completo da infraestrutura Demay's..."
echo "=================================================="

# 1. Configurar infraestrutura base
echo "1️⃣ Configurando infraestrutura base..."
./infrastructure/setup_aws.sh

echo ""
echo "⏳ Aguardando recursos ficarem disponíveis..."
sleep 30

# 2. Deploy do site estático
echo ""
echo "2️⃣ Fazendo deploy do site estático..."
./infrastructure/deploy_website.sh

# 3. Deploy da função Lambda
echo ""
echo "3️⃣ Fazendo deploy da função Lambda..."
./infrastructure/deploy_lambda.sh

# 4. Deploy do EC2, ALB e ASG
echo ""
echo "4️⃣ Fazendo deploy do EC2, ALB e ASG..."
./infrastructure/deploy_ec2.sh

# 5. Atualizar link no site estático
echo ""
echo "5️⃣ Atualizando links no site..."
source infrastructure/config.env

# Atualizar clientes.html com URL do ALB
sed -i.bak "s|#|http://$ALB_DNS|g" website/clientes.html
sed -i.bak "s|A área de clientes será disponibilizada após a configuração da infraestrutura AWS.|Área de clientes ativa! Clique para acessar.|g" website/clientes.html

# Re-deploy do site atualizado
aws s3 sync website/ s3://$S3_BUCKET_WEBSITE --delete --region $AWS_REGION

echo ""
echo "🎉 Deploy completo finalizado com sucesso!"
echo "=================================================="
echo ""
echo "📋 Resumo da infraestrutura:"
echo "   🌐 Site estático: $WEBSITE_URL"
echo "   🖥️ Área de clientes: http://$ALB_DNS"
echo "   📦 Bucket uploads: $S3_BUCKET_UPLOADS"
echo "   🗄️ Tabela DynamoDB: $DYNAMODB_TABLE"
echo "   ⚡ Função Lambda: $PROJECT_NAME-converter"
echo ""
echo "🧪 Testes recomendados:"
echo "   1. Acesse o site estático"
echo "   2. Navegue até a área de clientes"
echo "   3. Teste upload de uma imagem"
echo "   4. Verifique conversão Base64"
echo "   5. Valide logs no CloudWatch"
echo ""
echo "📄 Próximos passos:"
echo "   1. Documentar arquitetura"
echo "   2. Implementar monitoramento"
echo "   3. Configurar alertas"
echo "   4. Executar testes de carga"