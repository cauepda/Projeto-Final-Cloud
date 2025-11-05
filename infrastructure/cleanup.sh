#!/bin/bash

# Script para limpar todos os recursos AWS criados
# ⚠️ CUIDADO: Este script remove TODOS os recursos do projeto

set -e

echo "⚠️  ATENÇÃO: Este script irá DELETAR todos os recursos AWS do projeto!"
echo "Isso inclui:"
echo "- Instâncias EC2"
echo "- Load Balancers"
echo "- Auto Scaling Groups"
echo "- Função Lambda"
echo "- Tabela DynamoDB"
echo "- Buckets S3 (e todo o conteúdo)"
echo "- VPC e componentes de rede"
echo "- Roles e políticas IAM"
echo ""
read -p "Tem certeza que deseja continuar? (digite 'DELETE' para confirmar): " confirmation

if [ "$confirmation" != "DELETE" ]; then
    echo "Operação cancelada."
    exit 0
fi

# Carregar configurações se existirem
if [ -f "infrastructure/config.env" ]; then
    source infrastructure/config.env
    echo "✅ Configurações carregadas"
else
    echo "❌ Arquivo config.env não encontrado. Definindo valores padrão..."
    PROJECT_NAME="demays-infra"
    AWS_REGION="us-east-1"
fi

echo ""
echo "🗑️ Iniciando limpeza dos recursos..."

# 1. Deletar Auto Scaling Group
echo "1️⃣ Removendo Auto Scaling Group..."
if aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names $PROJECT_NAME-asg --region $AWS_REGION >/dev/null 2>&1; then
    # Definir capacidade para 0
    aws autoscaling update-auto-scaling-group \
        --auto-scaling-group-name $PROJECT_NAME-asg \
        --min-size 0 \
        --max-size 0 \
        --desired-capacity 0 \
        --region $AWS_REGION
    
    echo "   Aguardando instâncias terminarem..."
    sleep 30
    
    # Deletar ASG
    aws autoscaling delete-auto-scaling-group \
        --auto-scaling-group-name $PROJECT_NAME-asg \
        --force-delete \
        --region $AWS_REGION
    
    echo "   ✅ ASG removido"
else
    echo "   ⚠️ ASG não encontrado"
fi

# 2. Deletar Launch Configuration
echo "2️⃣ Removendo Launch Configuration..."
if aws autoscaling describe-launch-configurations --launch-configuration-names $PROJECT_NAME-lc --region $AWS_REGION >/dev/null 2>&1; then
    aws autoscaling delete-launch-configuration \
        --launch-configuration-name $PROJECT_NAME-lc \
        --region $AWS_REGION
    echo "   ✅ Launch Configuration removido"
else
    echo "   ⚠️ Launch Configuration não encontrado"
fi

# 3. Deletar Load Balancer
echo "3️⃣ Removendo Application Load Balancer..."
if [ ! -z "$ALB_ARN" ]; then
    aws elbv2 delete-load-balancer --load-balancer-arn $ALB_ARN --region $AWS_REGION
    echo "   ✅ ALB removido"
else
    # Tentar encontrar por nome
    ALB_ARN=$(aws elbv2 describe-load-balancers --names $PROJECT_NAME-alb --query 'LoadBalancers[0].LoadBalancerArn' --output text --region $AWS_REGION 2>/dev/null || echo "")
    if [ ! -z "$ALB_ARN" ] && [ "$ALB_ARN" != "None" ]; then
        aws elbv2 delete-load-balancer --load-balancer-arn $ALB_ARN --region $AWS_REGION
        echo "   ✅ ALB removido"
    else
        echo "   ⚠️ ALB não encontrado"
    fi
fi

# 4. Deletar Target Group
echo "4️⃣ Removendo Target Group..."
if [ ! -z "$TG_ARN" ]; then
    aws elbv2 delete-target-group --target-group-arn $TG_ARN --region $AWS_REGION
    echo "   ✅ Target Group removido"
else
    # Tentar encontrar por nome
    TG_ARN=$(aws elbv2 describe-target-groups --names $PROJECT_NAME-tg --query 'TargetGroups[0].TargetGroupArn' --output text --region $AWS_REGION 2>/dev/null || echo "")
    if [ ! -z "$TG_ARN" ] && [ "$TG_ARN" != "None" ]; then
        aws elbv2 delete-target-group --target-group-arn $TG_ARN --region $AWS_REGION
        echo "   ✅ Target Group removido"
    else
        echo "   ⚠️ Target Group não encontrado"
    fi
fi

# 5. Deletar Função Lambda
echo "5️⃣ Removendo Função Lambda..."
if aws lambda get-function --function-name $PROJECT_NAME-converter --region $AWS_REGION >/dev/null 2>&1; then
    aws lambda delete-function --function-name $PROJECT_NAME-converter --region $AWS_REGION
    echo "   ✅ Função Lambda removida"
else
    echo "   ⚠️ Função Lambda não encontrada"
fi

# 6. Deletar Tabela DynamoDB
echo "6️⃣ Removendo Tabela DynamoDB..."
if [ ! -z "$DYNAMODB_TABLE" ]; then
    if aws dynamodb describe-table --table-name $DYNAMODB_TABLE --region $AWS_REGION >/dev/null 2>&1; then
        aws dynamodb delete-table --table-name $DYNAMODB_TABLE --region $AWS_REGION
        echo "   ✅ Tabela DynamoDB removida"
    else
        echo "   ⚠️ Tabela DynamoDB não encontrada"
    fi
else
    echo "   ⚠️ Nome da tabela DynamoDB não definido"
fi

# 7. Esvaziar e deletar buckets S3
echo "7️⃣ Removendo Buckets S3..."

# Bucket do site
if [ ! -z "$S3_BUCKET_WEBSITE" ]; then
    if aws s3 ls s3://$S3_BUCKET_WEBSITE --region $AWS_REGION >/dev/null 2>&1; then
        aws s3 rm s3://$S3_BUCKET_WEBSITE --recursive
        aws s3 rb s3://$S3_BUCKET_WEBSITE --region $AWS_REGION
        echo "   ✅ Bucket website removido"
    else
        echo "   ⚠️ Bucket website não encontrado"
    fi
fi

# Bucket de uploads
if [ ! -z "$S3_BUCKET_UPLOADS" ]; then
    if aws s3 ls s3://$S3_BUCKET_UPLOADS --region $AWS_REGION >/dev/null 2>&1; then
        aws s3 rm s3://$S3_BUCKET_UPLOADS --recursive
        aws s3 rb s3://$S3_BUCKET_UPLOADS --region $AWS_REGION
        echo "   ✅ Bucket uploads removido"
    else
        echo "   ⚠️ Bucket uploads não encontrado"
    fi
fi

# 8. Deletar Security Groups
echo "8️⃣ Removendo Security Groups..."

# Aguardar recursos dependentes serem removidos
echo "   Aguardando recursos dependentes..."
sleep 60

if [ ! -z "$ALB_SG" ]; then
    aws ec2 delete-security-group --group-id $ALB_SG --region $AWS_REGION 2>/dev/null || echo "   ⚠️ Erro ao remover ALB SG"
fi

if [ ! -z "$EC2_SG" ]; then
    aws ec2 delete-security-group --group-id $EC2_SG --region $AWS_REGION 2>/dev/null || echo "   ⚠️ Erro ao remover EC2 SG"
fi

echo "   ✅ Security Groups removidos"

# 9. Deletar componentes de rede
echo "9️⃣ Removendo componentes de rede..."

if [ ! -z "$VPC_ID" ]; then
    # Deletar route tables (exceto a main)
    ROUTE_TABLES=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VPC_ID" --query 'RouteTables[?Associations[0].Main!=`true`].RouteTableId' --output text --region $AWS_REGION)
    for RT in $ROUTE_TABLES; do
        aws ec2 delete-route-table --route-table-id $RT --region $AWS_REGION 2>/dev/null || echo "   ⚠️ Erro ao remover route table $RT"
    done
    
    # Deletar subnets
    SUBNETS=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC_ID" --query 'Subnets[].SubnetId' --output text --region $AWS_REGION)
    for SUBNET in $SUBNETS; do
        aws ec2 delete-subnet --subnet-id $SUBNET --region $AWS_REGION 2>/dev/null || echo "   ⚠️ Erro ao remover subnet $SUBNET"
    done
    
    # Deletar Internet Gateway
    IGW_ID=$(aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$VPC_ID" --query 'InternetGateways[0].InternetGatewayId' --output text --region $AWS_REGION)
    if [ "$IGW_ID" != "None" ] && [ ! -z "$IGW_ID" ]; then
        aws ec2 detach-internet-gateway --internet-gateway-id $IGW_ID --vpc-id $VPC_ID --region $AWS_REGION
        aws ec2 delete-internet-gateway --internet-gateway-id $IGW_ID --region $AWS_REGION
    fi
    
    # Deletar VPC
    aws ec2 delete-vpc --vpc-id $VPC_ID --region $AWS_REGION
    echo "   ✅ VPC e componentes removidos"
else
    echo "   ⚠️ VPC ID não definido"
fi

# 10. Deletar Key Pair
echo "🔟 Removendo Key Pair..."
if aws ec2 describe-key-pairs --key-names $PROJECT_NAME-key --region $AWS_REGION >/dev/null 2>&1; then
    aws ec2 delete-key-pair --key-name $PROJECT_NAME-key --region $AWS_REGION
    rm -f $PROJECT_NAME-key.pem
    echo "   ✅ Key Pair removido"
else
    echo "   ⚠️ Key Pair não encontrado"
fi

# 11. Deletar IAM Roles e Policies
echo "1️⃣1️⃣ Removendo IAM Roles..."

# EC2 Role
if aws iam get-role --role-name $PROJECT_NAME-ec2-role >/dev/null 2>&1; then
    # Remover role do instance profile
    aws iam remove-role-from-instance-profile --instance-profile-name $PROJECT_NAME-ec2-profile --role-name $PROJECT_NAME-ec2-role 2>/dev/null || true
    
    # Deletar instance profile
    aws iam delete-instance-profile --instance-profile-name $PROJECT_NAME-ec2-profile 2>/dev/null || true
    
    # Deletar policy inline
    aws iam delete-role-policy --role-name $PROJECT_NAME-ec2-role --policy-name $PROJECT_NAME-ec2-policy 2>/dev/null || true
    
    # Deletar role
    aws iam delete-role --role-name $PROJECT_NAME-ec2-role
    echo "   ✅ EC2 Role removido"
fi

# Lambda Role
if aws iam get-role --role-name $PROJECT_NAME-lambda-role >/dev/null 2>&1; then
    # Detach managed policies
    aws iam detach-role-policy --role-name $PROJECT_NAME-lambda-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole 2>/dev/null || true
    
    # Delete inline policy
    aws iam delete-role-policy --role-name $PROJECT_NAME-lambda-role --policy-name $PROJECT_NAME-lambda-policy 2>/dev/null || true
    
    # Delete role
    aws iam delete-role --role-name $PROJECT_NAME-lambda-role
    echo "   ✅ Lambda Role removido"
fi

# 12. Limpar arquivos locais
echo "1️⃣2️⃣ Limpando arquivos locais..."
rm -f infrastructure/config.env
rm -f $PROJECT_NAME-key.pem
echo "   ✅ Arquivos locais limpos"

echo ""
echo "🎉 Limpeza concluída!"
echo ""
echo "📋 Recursos removidos:"
echo "   ✅ Auto Scaling Group e Launch Configuration"
echo "   ✅ Application Load Balancer e Target Group"
echo "   ✅ Função Lambda"
echo "   ✅ Tabela DynamoDB"
echo "   ✅ Buckets S3 (website e uploads)"
echo "   ✅ Security Groups"
echo "   ✅ VPC e componentes de rede"
echo "   ✅ Key Pair"
echo "   ✅ IAM Roles e Policies"
echo ""
echo "⚠️ Verifique no console AWS se todos os recursos foram removidos"
echo "💰 Isso deve parar todos os custos relacionados ao projeto"