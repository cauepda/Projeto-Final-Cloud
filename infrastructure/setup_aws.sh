#!/bin/bash

# Script de configuração da infraestrutura AWS
# Demay's Infra Company - Projeto Insper

set -e

# Configurações
REGION="us-east-1"
PROJECT_NAME="demays-infra"
BUCKET_WEBSITE="${PROJECT_NAME}-website-$(date +%s)"
BUCKET_UPLOADS="${PROJECT_NAME}-uploads-$(date +%s)"
DYNAMODB_TABLE="${PROJECT_NAME}-images"
LAMBDA_FUNCTION="${PROJECT_NAME}-converter"

echo "🚀 Iniciando configuração da infraestrutura AWS..."
echo "Região: $REGION"
echo "Projeto: $PROJECT_NAME"

# Verificar se AWS CLI está configurado
if ! aws sts get-caller-identity > /dev/null 2>&1; then
    echo "❌ AWS CLI não configurado. Execute: aws configure"
    exit 1
fi

echo "✅ AWS CLI configurado"

# 1. Criar buckets S3
echo "📦 Criando buckets S3..."

# Bucket para website estático
aws s3 mb s3://$BUCKET_WEBSITE --region $REGION
aws s3 website s3://$BUCKET_WEBSITE --index-document index.html --error-document 404.html

# Bucket para uploads (privado)
aws s3 mb s3://$BUCKET_UPLOADS --region $REGION

# Configurar CORS no bucket de uploads
cat > cors.json << EOF
{
    "CORSRules": [
        {
            "AllowedHeaders": ["*"],
            "AllowedMethods": ["PUT", "POST", "GET"],
            "AllowedOrigins": ["*"],
            "ExposeHeaders": ["ETag"],
            "MaxAgeSeconds": 3000
        }
    ]
}
EOF

aws s3api put-bucket-cors --bucket $BUCKET_UPLOADS --cors-configuration file://cors.json
rm cors.json

echo "✅ Buckets S3 criados:"
echo "   Website: $BUCKET_WEBSITE"
echo "   Uploads: $BUCKET_UPLOADS"

# 2. Criar tabela DynamoDB
echo "🗄️ Criando tabela DynamoDB..."

aws dynamodb create-table \
    --table-name $DYNAMODB_TABLE \
    --attribute-definitions \
        AttributeName=imageId,AttributeType=S \
        AttributeName=chunkIndex,AttributeType=S \
    --key-schema \
        AttributeName=imageId,KeyType=HASH \
        AttributeName=chunkIndex,KeyType=RANGE \
    --billing-mode PAY_PER_REQUEST \
    --region $REGION

echo "✅ Tabela DynamoDB criada: $DYNAMODB_TABLE"

# 3. Criar VPC e componentes de rede
echo "🌐 Criando VPC..."

VPC_ID=$(aws ec2 create-vpc \
    --cidr-block 10.0.0.0/16 \
    --tag-specifications "ResourceType=vpc,Tags=[{Key=Name,Value=${PROJECT_NAME}-vpc}]" \
    --query 'Vpc.VpcId' \
    --output text \
    --region $REGION)

# Internet Gateway
IGW_ID=$(aws ec2 create-internet-gateway \
    --tag-specifications "ResourceType=internet-gateway,Tags=[{Key=Name,Value=${PROJECT_NAME}-igw}]" \
    --query 'InternetGateway.InternetGatewayId' \
    --output text \
    --region $REGION)

aws ec2 attach-internet-gateway --vpc-id $VPC_ID --internet-gateway-id $IGW_ID --region $REGION

# Subnets públicas
SUBNET_PUB_1=$(aws ec2 create-subnet \
    --vpc-id $VPC_ID \
    --cidr-block 10.0.1.0/24 \
    --availability-zone ${REGION}a \
    --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=${PROJECT_NAME}-public-1a}]" \
    --query 'Subnet.SubnetId' \
    --output text \
    --region $REGION)

SUBNET_PUB_2=$(aws ec2 create-subnet \
    --vpc-id $VPC_ID \
    --cidr-block 10.0.2.0/24 \
    --availability-zone ${REGION}b \
    --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=${PROJECT_NAME}-public-1b}]" \
    --query 'Subnet.SubnetId' \
    --output text \
    --region $REGION)

# Habilitar IP público automático nas subnets
aws ec2 modify-subnet-attribute --subnet-id $SUBNET_PUB_1 --map-public-ip-on-launch --region $REGION
aws ec2 modify-subnet-attribute --subnet-id $SUBNET_PUB_2 --map-public-ip-on-launch --region $REGION

# Route table para subnets públicas
ROUTE_TABLE_ID=$(aws ec2 create-route-table \
    --vpc-id $VPC_ID \
    --tag-specifications "ResourceType=route-table,Tags=[{Key=Name,Value=${PROJECT_NAME}-public-rt}]" \
    --query 'RouteTable.RouteTableId' \
    --output text \
    --region $REGION)

aws ec2 create-route --route-table-id $ROUTE_TABLE_ID --destination-cidr-block 0.0.0.0/0 --gateway-id $IGW_ID --region $REGION
aws ec2 associate-route-table --subnet-id $SUBNET_PUB_1 --route-table-id $ROUTE_TABLE_ID --region $REGION
aws ec2 associate-route-table --subnet-id $SUBNET_PUB_2 --route-table-id $ROUTE_TABLE_ID --region $REGION

echo "✅ VPC criada:"
echo "   VPC ID: $VPC_ID"
echo "   Subnet 1: $SUBNET_PUB_1"
echo "   Subnet 2: $SUBNET_PUB_2"

# 4. Security Groups
echo "🔒 Criando Security Groups..."

# Security Group para ALB
ALB_SG=$(aws ec2 create-security-group \
    --group-name ${PROJECT_NAME}-alb-sg \
    --description "Security group for ALB" \
    --vpc-id $VPC_ID \
    --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=${PROJECT_NAME}-alb-sg}]" \
    --query 'GroupId' \
    --output text \
    --region $REGION)

aws ec2 authorize-security-group-ingress --group-id $ALB_SG --protocol tcp --port 80 --cidr 0.0.0.0/0 --region $REGION
aws ec2 authorize-security-group-ingress --group-id $ALB_SG --protocol tcp --port 443 --cidr 0.0.0.0/0 --region $REGION

# Security Group para EC2
EC2_SG=$(aws ec2 create-security-group \
    --group-name ${PROJECT_NAME}-ec2-sg \
    --description "Security group for EC2 instances" \
    --vpc-id $VPC_ID \
    --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=${PROJECT_NAME}-ec2-sg}]" \
    --query 'GroupId' \
    --output text \
    --region $REGION)

aws ec2 authorize-security-group-ingress --group-id $EC2_SG --protocol tcp --port 5000 --source-group $ALB_SG --region $REGION
aws ec2 authorize-security-group-ingress --group-id $EC2_SG --protocol tcp --port 22 --cidr 10.0.0.0/16 --region $REGION

echo "✅ Security Groups criados:"
echo "   ALB SG: $ALB_SG"
echo "   EC2 SG: $EC2_SG"

# 5. Criar roles IAM
echo "👤 Criando roles IAM..."

# Role para EC2
cat > ec2-trust-policy.json << EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Service": "ec2.amazonaws.com"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}
EOF

aws iam create-role \
    --role-name ${PROJECT_NAME}-ec2-role \
    --assume-role-policy-document file://ec2-trust-policy.json

cat > ec2-policy.json << EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetObject",
                "s3:PutObject",
                "s3:DeleteObject",
                "s3:GetObjectVersion"
            ],
            "Resource": "arn:aws:s3:::${BUCKET_UPLOADS}/*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "dynamodb:GetItem",
                "dynamodb:PutItem",
                "dynamodb:Query",
                "dynamodb:Scan"
            ],
            "Resource": "arn:aws:dynamodb:${REGION}:*:table/${DYNAMODB_TABLE}"
        }
    ]
}
EOF

aws iam put-role-policy \
    --role-name ${PROJECT_NAME}-ec2-role \
    --policy-name ${PROJECT_NAME}-ec2-policy \
    --policy-document file://ec2-policy.json

aws iam create-instance-profile --instance-profile-name ${PROJECT_NAME}-ec2-profile
aws iam add-role-to-instance-profile --instance-profile-name ${PROJECT_NAME}-ec2-profile --role-name ${PROJECT_NAME}-ec2-role

# Role para Lambda
cat > lambda-trust-policy.json << EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Service": "lambda.amazonaws.com"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}
EOF

aws iam create-role \
    --role-name ${PROJECT_NAME}-lambda-role \
    --assume-role-policy-document file://lambda-trust-policy.json

aws iam attach-role-policy \
    --role-name ${PROJECT_NAME}-lambda-role \
    --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole

cat > lambda-policy.json << EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetObject"
            ],
            "Resource": "arn:aws:s3:::${BUCKET_UPLOADS}/*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "dynamodb:PutItem"
            ],
            "Resource": "arn:aws:dynamodb:${REGION}:*:table/${DYNAMODB_TABLE}"
        }
    ]
}
EOF

aws iam put-role-policy \
    --role-name ${PROJECT_NAME}-lambda-role \
    --policy-name ${PROJECT_NAME}-lambda-policy \
    --policy-document file://lambda-policy.json

echo "✅ Roles IAM criados"

# Limpar arquivos temporários
rm -f ec2-trust-policy.json ec2-policy.json lambda-trust-policy.json lambda-policy.json

# 6. Salvar configurações
echo "💾 Salvando configurações..."

cat > infrastructure/config.env << EOF
# Configurações da infraestrutura AWS
AWS_REGION=$REGION
PROJECT_NAME=$PROJECT_NAME
S3_BUCKET_WEBSITE=$BUCKET_WEBSITE
S3_BUCKET_UPLOADS=$BUCKET_UPLOADS
DYNAMODB_TABLE=$DYNAMODB_TABLE
VPC_ID=$VPC_ID
SUBNET_PUB_1=$SUBNET_PUB_1
SUBNET_PUB_2=$SUBNET_PUB_2
ALB_SG=$ALB_SG
EC2_SG=$EC2_SG
EC2_INSTANCE_PROFILE=${PROJECT_NAME}-ec2-profile
LAMBDA_ROLE_ARN=arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):role/${PROJECT_NAME}-lambda-role
EOF

echo "✅ Configurações salvas em infrastructure/config.env"

echo ""
echo "🎉 Infraestrutura base criada com sucesso!"
echo ""
echo "📋 Próximos passos:"
echo "1. Deploy do site estático: ./deploy_website.sh"
echo "2. Deploy da função Lambda: ./deploy_lambda.sh"
echo "3. Criar instâncias EC2 e ALB: ./deploy_ec2.sh"
echo ""
echo "📄 Configurações importantes:"
echo "   Website bucket: $BUCKET_WEBSITE"
echo "   Uploads bucket: $BUCKET_UPLOADS"
echo "   DynamoDB table: $DYNAMODB_TABLE"
echo "   VPC ID: $VPC_ID"