#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SQL_FILE="$SCRIPT_DIR/db-scripts/init-sqlserver-rds.sql"
MONGO_FILE="$SCRIPT_DIR/db-scripts/init-mongodb.js"
K8S_DIR="$SCRIPT_DIR/k8s"

RDS_ENDPOINT="$1"
MONGO_IP="$2"
RDS_USER="${3:-adminsql}"
RDS_PASSWORD="${4:-YourStrongPassword2026}"

if [ -z "$RDS_ENDPOINT" ] || [ -z "$MONGO_IP" ]; then
  echo "Uso: bash deploy-all.sh <RDS_ENDPOINT> <MONGO_PRIVATE_IP>"
  exit 1
fi

echo "=== 1. Verificando nodos de K3s ==="
kubectl get nodes -o wide

echo "=== 2. Esperando a MongoDB ($MONGO_IP:27017) e inicializando colecciones ==="
until (echo > /dev/tcp/$MONGO_IP/27017) >/dev/null 2>&1; do
  echo "Esperando MongoDB..."
  sleep 5
done

if ! command -v mongosh &>/dev/null; then
  sudo apt-get update -y && sudo apt-get install -y gnupg curl
  curl -fsSL https://www.mongodb.org/static/pgp/server-7.0.asc | \
    sudo gpg -o /usr/share/keyrings/mongodb-server-7.0.gpg --dearmor --yes
  echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg ] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/7.0 multiverse" | \
    sudo tee /etc/apt/sources.list.d/mongodb-org-7.0.list > /dev/null
  sudo apt-get update -y && sudo apt-get install -y mongodb-mongosh
fi

sed -i 's/\r$//' "$MONGO_FILE"
mongosh --host "$MONGO_IP" --port 27017 -u "admin" -p "Mongo12345!" --authenticationDatabase "admin" "$MONGO_FILE"
echo "[OK] MongoDB poblado desde db-scripts/init-mongodb.js."

echo "=== 3. Instalando sqlcmd (si falta) e inicializando RDS SQL Server ==="
if ! command -v sqlcmd &>/dev/null; then
  sudo apt-get update -y && sudo apt-get install -y bzip2 curl
  curl -fsSL -o /tmp/sqlcmd.tar.bz2 "https://github.com/microsoft/go-sqlcmd/releases/download/v1.11.0/sqlcmd-linux-amd64.tar.bz2"
  tar -xjf /tmp/sqlcmd.tar.bz2 -C /tmp
  sudo mv /tmp/sqlcmd /usr/local/bin/sqlcmd
  sudo chmod +x /usr/local/bin/sqlcmd
  rm -f /tmp/sqlcmd.tar.bz2
fi

sqlcmd -S "$RDS_ENDPOINT,1433" -U "$RDS_USER" -P "$RDS_PASSWORD" -C -i "$SQL_FILE"
echo "[OK] Tablas creadas en BodegaPeiranoDBF."

echo "=== 4. Inyectando endpoints en ConfigMap y Secret ==="
sed -i "s|__RDS_ENDPOINT__|$RDS_ENDPOINT|g" "$K8S_DIR/02-configmap.yaml"
sed -i "s|__MONGO_PRIVATE_IP__|$MONGO_IP|g" "$K8S_DIR/02-configmap.yaml"
sed -i "s|__MONGO_PRIVATE_IP__|$MONGO_IP|g" "$K8S_DIR/03-secret.yaml"

echo "=== 5. Desplegando manifiestos en Kubernetes ==="
kubectl apply -f "$K8S_DIR/01-namespace.yaml"
kubectl apply -f "$K8S_DIR/02-configmap.yaml"
kubectl apply -f "$K8S_DIR/03-secret.yaml"
kubectl apply -f "$K8S_DIR/04-backend-deployment.yaml"
kubectl apply -f "$K8S_DIR/05-backend-service.yaml"
kubectl apply -f "$K8S_DIR/13-backend-ba-deployment.yaml"
kubectl apply -f "$K8S_DIR/14-backend-ba-service.yaml"
kubectl apply -f "$K8S_DIR/06-frontend-deployment.yaml"
kubectl apply -f "$K8S_DIR/07-frontend-service.yaml"

echo "=== 6. Estado final de los Pods ==="
kubectl get pods -n bodega-app -o wide