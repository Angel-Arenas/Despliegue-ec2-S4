#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OBS_DIR="$SCRIPT_DIR/k8s/observability"

echo "=== 1. Instalando Helm 3 (si falta) ==="
if ! command -v helm &>/dev/null; then
  curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
fi

echo "=== 2. Agregando repositorio prometheus-community ==="
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts || true
helm repo update

echo "=== 3. Desplegando Prometheus + Grafana (kube-prometheus-stack) ==="
kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -

cat << 'EOF' > /tmp/prom-values.yaml
grafana:
  adminPassword: "AdminBodega2026!"
  service:
    type: NodePort
    nodePort: 30300
  nodeSelector:
    node-role: observability-worker
  resources:
    requests:
      cpu: 100m
      memory: 256Mi
    limits:
      cpu: 300m
      memory: 512Mi

prometheus:
  service:
    type: NodePort
    nodePort: 30900
  prometheusSpec:
    serviceMonitorSelectorNilUsesHelmValues: false
    podMonitorSelectorNilUsesHelmValues: false
    nodeSelector:
      node-role: observability-worker
    retention: 2d
    resources:
      requests:
        cpu: 200m
        memory: 512Mi
      limits:
        cpu: 500m
        memory: 1Gi

alertmanager:
  enabled: false

kube-state-metrics:
  nodeSelector:
    node-role: observability-worker

prometheusOperator:
  nodeSelector:
    node-role: observability-worker
EOF

helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  -f /tmp/prom-values.yaml \
  --wait --timeout 5m

rm -f /tmp/prom-values.yaml
echo "[OK] Prometheus y Grafana desplegados."

echo "=== 4. Desplegando Apache Kafka en bodega-app ==="
kubectl apply -f "$OBS_DIR/01-kafka.yaml"
kubectl rollout status deployment/kafka-deployment -n bodega-app --timeout=180s

echo "=== 5. Creando topico bodega-eventos (4 particiones) ==="
KAFKA_POD=$(kubectl get pod -n bodega-app -l app=kafka -o jsonpath="{.items[0].metadata.name}")
kubectl exec -n bodega-app "$KAFKA_POD" -- \
  /opt/kafka/bin/kafka-topics.sh \
  --bootstrap-server localhost:9092 \
  --create --if-not-exists \
  --topic bodega-eventos \
  --partitions 4 \
  --replication-factor 1

echo "=== 6. Desplegando Kafka Exporter, ServiceMonitor y Consumidor con HPA ==="
kubectl apply -f "$OBS_DIR/02-kafka-exporter.yaml"
kubectl apply -f "$OBS_DIR/03-event-consumer-hpa.yaml"

echo "=== 7. Verificacion final ==="
kubectl get pods -n monitoring -o wide
kubectl get pods -n bodega-app -l 'app in (kafka,kafka-exporter,event-consumer)' -o wide
kubectl get hpa -n bodega-app

PUBLIC_IP=$(curl -s ifconfig.me || echo "<MASTER_PUBLIC_IP>")
echo "------------------------------------------------------------"
echo "Grafana:    http://$PUBLIC_IP:30300  (admin / AdminBodega2026!)"
echo "Prometheus: http://$PUBLIC_IP:30900"
echo "------------------------------------------------------------"
