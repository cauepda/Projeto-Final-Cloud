#!/bin/bash

# Deploy das instâncias EC2, ALB e ASG
set -e

# Carregar configurações
source infrastructure/config.env

echo "🖥️ Fazendo deploy do EC2, ALB e ASG..."

# Criar key pair se não existir
KEY_NAME="$PROJECT_NAME-key"
if ! aws ec2 describe-key-pairs --key-names $KEY_NAME --region $AWS_REGION >/dev/null 2>&1; then
    aws ec2 create-key-pair --key-name $KEY_NAME --query 'KeyMaterial' --output text --region $AWS_REGION > $KEY_NAME.pem
    chmod 400 $KEY_NAME.pem
    echo "🔑 Key pair criado: $KEY_NAME.pem"
fi

# Obter AMI ID mais recente do Amazon Linux 2
AMI_ID=$(aws ec2 describe-images \
    --owners amazon \
    --filters "Name=name,Values=amzn2-ami-hvm-*-x86_64-gp2" "Name=state,Values=available" \
    --query 'Images | sort_by(@, &CreationDate) | [-1].ImageId' \
    --output text \
    --region $AWS_REGION)

echo "📦 AMI ID: $AMI_ID"

# Criar user data script
cat > user-data.sh << 'EOF'
#!/bin/bash
yum update -y
yum install -y python3 python3-pip git

# Instalar aplicação
cd /home/ec2-user
git clone https://github.com/seu-usuario/demays-infra.git || echo "Usando código local"

# Se não conseguir clonar, criar estrutura local
if [ ! -d "demays-infra" ]; then
    mkdir -p demays-infra/client-area
    # Código será copiado via SCP após criação da instância
fi

cd demays-infra/client-area
pip3 install -r requirements.txt

# Configurar variáveis de ambiente
cat > /etc/environment << ENVEOF
S3_BUCKET=BUCKET_PLACEHOLDER
DYNAMODB_TABLE=TABLE_PLACEHOLDER
AWS_REGION=REGION_PLACEHOLDER
ENVEOF

# Criar serviço systemd
cat > /etc/systemd/system/demays-app.service << SERVICEEOF
[Unit]
Description=Demays Client Area
After=network.target

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/home/ec2-user/demays-infra/client-area
Environment=PATH=/usr/local/bin:/usr/bin:/bin
EnvironmentFile=/etc/environment
ExecStart=/usr/bin/python3 -m gunicorn --bind 0.0.0.0:5000 app:app
Restart=always

[Install]
WantedBy=multi-user.target
SERVICEEOF

# Substituir placeholders
sed -i "s/BUCKET_PLACEHOLDER/$S3_BUCKET_UPLOADS/g" /etc/environment
sed -i "s/TABLE_PLACEHOLDER/$DYNAMODB_TABLE/g" /etc/environment
sed -i "s/REGION_PLACEHOLDER/$AWS_REGION/g" /etc/environment

systemctl daemon-reload
systemctl enable demays-app
systemctl start demays-app
EOF

# Substituir variáveis no user-data
sed -i.bak "s/BUCKET_PLACEHOLDER/$S3_BUCKET_UPLOADS/g" user-data.sh
sed -i.bak "s/TABLE_PLACEHOLDER/$DYNAMODB_TABLE/g" user-data.sh
sed -i.bak "s/REGION_PLACEHOLDER/$AWS_REGION/g" user-data.sh

# Criar Target Group
TG_ARN=$(aws elbv2 create-target-group \
    --name $PROJECT_NAME-tg \
    --protocol HTTP \
    --port 5000 \
    --vpc-id $VPC_ID \
    --health-check-path /health \
    --health-check-interval-seconds 30 \
    --health-check-timeout-seconds 5 \
    --healthy-threshold-count 2 \
    --unhealthy-threshold-count 3 \
    --region $AWS_REGION \
    --query 'TargetGroups[0].TargetGroupArn' \
    --output text)

echo "🎯 Target Group criado: $TG_ARN"

# Criar Application Load Balancer
ALB_ARN=$(aws elbv2 create-load-balancer \
    --name $PROJECT_NAME-alb \
    --subnets $SUBNET_PUB_1 $SUBNET_PUB_2 \
    --security-groups $ALB_SG \
    --region $AWS_REGION \
    --query 'LoadBalancers[0].LoadBalancerArn' \
    --output text)

# Obter DNS do ALB
ALB_DNS=$(aws elbv2 describe-load-balancers \
    --load-balancer-arns $ALB_ARN \
    --query 'LoadBalancers[0].DNSName' \
    --output text \
    --region $AWS_REGION)

echo "⚖️ ALB criado: $ALB_DNS"

# Criar Listener
aws elbv2 create-listener \
    --load-balancer-arn $ALB_ARN \
    --protocol HTTP \
    --port 80 \
    --default-actions Type=forward,TargetGroupArn=$TG_ARN \
    --region $AWS_REGION

# Criar Launch Template
aws ec2 create-launch-template \
    --launch-template-name $PROJECT_NAME-lt \
    --launch-template-data "{
        \"ImageId\":\"$AMI_ID\",
        \"InstanceType\":\"t3.micro\",
        \"KeyName\":\"$KEY_NAME\",
        \"SecurityGroupIds\":[\"$EC2_SG\"],
        \"IamInstanceProfile\":{\"Name\":\"$EC2_INSTANCE_PROFILE\"},
        \"UserData\":\"$(base64 -i user-data.sh)\"
    }" \
    --region $AWS_REGION

# Criar Auto Scaling Group
aws autoscaling create-auto-scaling-group \
    --auto-scaling-group-name $PROJECT_NAME-asg \
    --launch-template "LaunchTemplateName=$PROJECT_NAME-lt,Version=\$Latest" \
    --min-size 2 \
    --max-size 4 \
    --desired-capacity 2 \
    --target-group-arns $TG_ARN \
    --vpc-zone-identifier "$SUBNET_PUB_1,$SUBNET_PUB_2" \
    --health-check-type ELB \
    --health-check-grace-period 300 \
    --region $AWS_REGION

# Aguardar instâncias ficarem saudáveis
echo "⏳ Aguardando instâncias ficarem saudáveis..."
sleep 60

# Obter IPs das instâncias para copiar código
INSTANCE_IDS=$(aws autoscaling describe-auto-scaling-groups \
    --auto-scaling-group-names $PROJECT_NAME-asg \
    --query 'AutoScalingGroups[0].Instances[].InstanceId' \
    --output text \
    --region $AWS_REGION)

echo "📋 Instâncias criadas: $INSTANCE_IDS"

# Copiar código da aplicação para as instâncias
for INSTANCE_ID in $INSTANCE_IDS; do
    INSTANCE_IP=$(aws ec2 describe-instances \
        --instance-ids $INSTANCE_ID \
        --query 'Reservations[0].Instances[0].PublicIpAddress' \
        --output text \
        --region $AWS_REGION)
    
    if [ "$INSTANCE_IP" != "None" ]; then
        echo "📤 Copiando código para instância $INSTANCE_ID ($INSTANCE_IP)..."
        
        # Aguardar SSH ficar disponível
        while ! nc -z $INSTANCE_IP 22; do
            echo "Aguardando SSH..."
            sleep 10
        done
        
        # Copiar arquivos da aplicação
        scp -i $KEY_NAME.pem -o StrictHostKeyChecking=no -r client-area/ ec2-user@$INSTANCE_IP:/home/ec2-user/demays-infra/
        
        # Reiniciar serviço
        ssh -i $KEY_NAME.pem -o StrictHostKeyChecking=no ec2-user@$INSTANCE_IP "sudo systemctl restart demays-app"
    fi
done

# Limpar arquivos temporários
rm user-data.sh

# Salvar informações no config
echo "ALB_DNS=$ALB_DNS" >> infrastructure/config.env
echo "ALB_ARN=$ALB_ARN" >> infrastructure/config.env
echo "TG_ARN=$TG_ARN" >> infrastructure/config.env

echo "✅ EC2, ALB e ASG deployados com sucesso!"
echo "🔗 URL da aplicação: http://$ALB_DNS"
echo "🔑 Chave SSH: $KEY_NAME.pem"