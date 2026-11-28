terraform {
  required_providers {
    aws    = { source = "hashicorp/aws", version = "~> 5.0" }
    tls    = { source = "hashicorp/tls", version = "~> 4.0" }
    local  = { source = "hashicorp/local", version = "~> 2.4" }
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }
}

provider "aws" {
  region = var.aws_region
}

# ==========================================================
# 1. VPC POR DEFECTO Y AMI UBUNTU 22.04 LTS
# ==========================================================
data "aws_vpc" "default" {
  default = true
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }
}

# ==========================================================
# 2. LLAVES .PEM AUTOMATICAS (1 POR INSTANCIA)
# ==========================================================
locals {
  instancias = toset([
    "master",
    "worker-frontend",
    "worker-backend",
    "worker-backend-ba",
    "worker-observability",
    "mongodb"
  ])

  workers = {
    "worker-frontend"      = "frontend-worker"
    "worker-backend"       = "backend-worker"
    "worker-backend-ba"    = "backend-ba-worker"
    "worker-observability" = "observability-worker"
  }
}

resource "tls_private_key" "llaves" {
  for_each  = local.instancias
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "llaves_aws" {
  for_each   = local.instancias
  key_name   = "key-bodega-${each.key}"
  public_key = tls_private_key.llaves[each.key].public_key_openssh
}

resource "local_file" "archivo_pem" {
  for_each        = local.instancias
  content         = tls_private_key.llaves[each.key].private_key_pem
  filename        = "${path.module}/keys/key-${each.key}.pem"
  file_permission = "0400"
}

# ==========================================================
# 3. SECURITY GROUPS (SEGURIDAD SIN SUBREDES)
# ==========================================================
resource "aws_security_group" "sg_k3s" {
  name        = "bodega-k3s-cluster-sg"
  description = "Trafico interno K3s/Flannel/CoreDNS, SSH y NodePort"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "Comunicacion total interna del cluster K3s"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "K3s API"
    from_port   = 6443
    to_port     = 6443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "NodePort servicios web"
    from_port   = 30000
    to_port     = 32767
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "sg_mongodb" {
  name        = "bodega-mongodb-sg"
  description = "Acceso a MongoDB solo desde el cluster K3s"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description     = "MongoDB solo desde nodos K3s"
    from_port       = 27017
    to_port         = 27017
    protocol        = "tcp"
    security_groups = [aws_security_group.sg_k3s.id]
  }

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "sg_rds" {
  name        = "bodega-rds-sqlserver-sg"
  description = "Acceso a RDS SQL Server solo desde el cluster K3s"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description     = "SQL Server solo desde nodos K3s"
    from_port       = 1433
    to_port         = 1433
    protocol        = "tcp"
    security_groups = [aws_security_group.sg_k3s.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# ==========================================================
# 4. BUCKET S3 PARA BACKUPS (DESACTIVADO POR SCP AWS ACADEMY)
# ==========================================================
# resource "random_id" "s3_suffix" {
#   byte_length = 4
# }
#
# resource "aws_s3_bucket" "backups" {
#   bucket        = "bodega-peirano-backups-${random_id.s3_suffix.hex}"
#   force_destroy = true
#
#   tags = {
#     Name = "bodega-peirano-backups"
#   }
# }

# ==========================================================
# 5. RDS SQL SERVER EXPRESS
# ==========================================================
resource "aws_db_instance" "sqlserver" {
  identifier             = "bodega-peirano-sql"
  engine                 = "sqlserver-ex"
  engine_version         = "15.00"
  instance_class         = "db.t3.micro"
  allocated_storage      = 20
  storage_type           = "gp2"
  license_model          = "license-included"
  username               = var.rds_username
  password               = var.rds_password
  vpc_security_group_ids = [aws_security_group.sg_rds.id]
  publicly_accessible    = false
  skip_final_snapshot    = true
  multi_az               = false
}

# ==========================================================
# 6. EC2 MONGODB INDEPENDIENTE (LOS DATOS LOS CARGA deploy-all.sh)
# ==========================================================
resource "aws_instance" "mongodb" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  key_name               = aws_key_pair.llaves_aws["mongodb"].key_name
  vpc_security_group_ids = [aws_security_group.sg_mongodb.id]
  iam_instance_profile   = "LabInstanceProfile"

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  user_data = <<-EOF
    #!/bin/bash
    exec > >(tee /var/log/user-data.log|logger -t user-data -s 2>/dev/console) 2>&1
    export DEBIAN_FRONTEND=noninteractive

    while fuser /var/lib/dpkg/lock >/dev/null 2>&1 || fuser /var/lib/apt/lists/lock >/dev/null 2>&1; do sleep 10; done

    apt-get update
    apt-get install -y gnupg curl lsb-release

    curl -fsSL https://www.mongodb.org/static/pgp/server-7.0.asc | \
       gpg -o /usr/share/keyrings/mongodb-server-7.0.gpg --dearmor --yes

    echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg ] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/7.0 multiverse" | tee /etc/apt/sources.list.d/mongodb-org-7.0.list

    apt-get update
    apt-get install -y mongodb-org

    systemctl daemon-reload
    systemctl enable mongod
    systemctl start mongod
    sleep 15

    mongosh <<'MONGO_USER'
    use admin
    db.createUser({
      user: "admin",
      pwd: "Mongo12345!",
      roles: [ { role: "root", db: "admin" } ]
    })
    MONGO_USER

    sed -i 's/bindIp: 127.0.0.1/bindIp: 0.0.0.0/' /etc/mongod.conf
    printf "\nsecurity:\n  authorization: enabled\n" >> /etc/mongod.conf
    systemctl restart mongod
    echo "MongoDB listo y escuchando en 0.0.0.0:27017."
  EOF

  tags = {
    Name = "ec2-bodega-mongodb"
  }
}

# ==========================================================
# 7. EC2 K3S MASTER (SIN TRAEFIK, TOKEN FIJO, 3GB SWAP)
# ==========================================================
resource "aws_instance" "k3s_master" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  key_name               = aws_key_pair.llaves_aws["master"].key_name
  vpc_security_group_ids = [aws_security_group.sg_k3s.id]
  iam_instance_profile   = "LabInstanceProfile"
  depends_on             = [aws_db_instance.sqlserver, aws_instance.mongodb]

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  user_data = <<-EOF
    #!/bin/bash
    exec > >(tee /var/log/user-data.log|logger -t user-data -s 2>/dev/console) 2>&1

    # Swap 3GB
    fallocate -l 3G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
    echo '/swapfile none swap sw 0 0' >> /etc/fstab

    # Instalar K3s Master con token fijo y sin Traefik (usamos NodePort)
    curl -sfL https://get.k3s.io | K3S_TOKEN="${var.k3s_token}" sh -s - server \
      --disable traefik \
      --write-kubeconfig-mode 644

    # Configurar kubectl para ubuntu
    mkdir -p /home/ubuntu/.kube
    cp /etc/rancher/k3s/k3s.yaml /home/ubuntu/.kube/config
    chown -R ubuntu:ubuntu /home/ubuntu/.kube
    chmod 600 /home/ubuntu/.kube/config
    echo 'export KUBECONFIG=/home/ubuntu/.kube/config' >> /home/ubuntu/.bashrc
  EOF

  tags = {
    Name = "ec2-bodega-k3s-master"
  }
}

# ==========================================================
# 8. EC2 K3S WORKERS (3 NODOS CON ETIQUETAS Y ESPERA AL MASTER)
# ==========================================================
resource "aws_instance" "k3s_workers" {
  for_each               = local.workers
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = each.key == "worker-observability" ? "t3.medium" : var.instance_type
  key_name               = aws_key_pair.llaves_aws[each.key].key_name
  vpc_security_group_ids = [aws_security_group.sg_k3s.id]
  iam_instance_profile   = "LabInstanceProfile"
  depends_on             = [aws_instance.k3s_master]

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  user_data = <<-EOF
    #!/bin/bash
    exec > >(tee /var/log/user-data.log|logger -t user-data -s 2>/dev/console) 2>&1

    # Swap 3GB
    fallocate -l 3G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
    echo '/swapfile none swap sw 0 0' >> /etc/fstab

    # Esperar a que el Master abra el puerto 6443
    MASTER_IP="${aws_instance.k3s_master.private_ip}"
    until (echo > /dev/tcp/$MASTER_IP/6443) >/dev/null 2>&1; do
      echo "Esperando al Master K3s en $MASTER_IP:6443..."
      sleep 5
    done

    # Unirse al cluster con la etiqueta del worker
    curl -sfL https://get.k3s.io | \
      K3S_URL="https://$MASTER_IP:6443" \
      K3S_TOKEN="${var.k3s_token}" \
      INSTALL_K3S_EXEC="agent --node-label node-role=${each.value}" sh -
  EOF

  tags = {
    Name = "ec2-bodega-${each.key}"
  }
}