# Manual de Despliegue Técnico y Análisis de Fallas: Bodega Peirano

## 1. Descripción General y Arquitectura

El presente documento detalla el aprovisionamiento de infraestructura como código (IaC), el despliegue orquestado de los servicios de **Bodega Peirano**, la integración de mensajería orientada a eventos con **Apache Kafka**, el monitoreo en tiempo real mediante **Prometheus y Grafana**, y el análisis técnico de escenarios de falla provocados sobre el clúster.

### 1.1 Topología de Infraestructura en AWS

La arquitectura opera sobre la VPC por defecto de AWS (`us-east-1`), segmentada a nivel de red mediante tres Security Groups (`bodega-k3s-cluster-sg`, `bodega-mongodb-sg` y `bodega-rds-sqlserver-sg`). El acceso a las bases de datos está restringido exclusivamente al tráfico interno procedente de los nodos del clúster K3s.

| Componente / Instancia | Tipo AWS | Rol / Etiqueta (`node-role`) | Servicios Alojados | Puertos Relevantes |
| :--- | :--- | :--- | :--- | :--- |
| `ec2-bodega-k3s-master` | `t3.small` | Control Plane | K3s Server (sin Traefik), API Server, `kubectl`, Helm | 22 (SSH), 6443 (API), 30000-32767 (NodePort) |
| `ec2-bodega-worker-frontend` | `t3.small` | `frontend-worker` | Frontend Angular (2 réplicas) | 80 interno / 30080 NodePort |
| `ec2-bodega-worker-backend` | `t3.small` | `backend-worker` | Backend Spring Boot WebFlux (2 réplicas) | 8085 ClusterIP (30885 NodePort opcional) |
| `ec2-bodega-worker-backend-ba` | `t3.small` | `backend-ba-worker` | Backend Analítico FastAPI (2 réplicas) | 8000 ClusterIP (30800 NodePort opcional) |
| `ec2-bodega-worker-observability` | `t3.medium` | `observability-worker` | Kafka (KRaft), Kafka Exporter, Event Consumer + HPA, Prometheus, Grafana | 9092, 9308 internos / 30300 (Grafana), 30900 (Prometheus) |
| `ec2-bodega-mongodb` | `t3.small` | Base de Datos NoSQL | MongoDB 7.0 (`BodegaPeiranoDB`) | 27017 (solo desde `sg_k3s`), 22 (SSH) |
| `bodega-peirano-sql` | `db.t3.micro` | Base de Datos Relacional | Amazon RDS SQL Server Express 15.00 (`BodegaPeiranoDBF`) | 1433 (solo desde `sg_k3s`, acceso privado) |

### 1.2 Decisiones de Diseño

* **Aislamiento de cargas con `nodeSelector`:** Cada capa de la aplicación se asigna a un worker específico para evitar contención de CPU y RAM entre la aplicación web y el stack de observabilidad.
* **Memoria Swap de 3 GB:** Todos los nodos K3s aprovisionan un archivo swap de 3 GB en el arranque (`user_data`) para prevenir caídas abruptas del sistema operativo en instancias con recursos ajustados.
* **K3s sin Traefik:** Se deshabilita el controlador Traefik por defecto para reducir el consumo base de memoria y exponer los servicios mediante `NodePort` y comunicación interna por DNS de Kubernetes (`ClusterIP`).
* **Apache Kafka en modo KRaft:** Se despliega Kafka 3.7.1 prescindiendo de Apache Zookeeper, simplificando la administración y reduciendo la huella de memoria en el nodo de observabilidad.

---

## 2. Estructura del Proyecto y Requisitos Previos

### 2.1 Requisitos en la Estación Local

* Terraform v1.5 o superior.
* Credenciales activas de AWS configuradas por variables de entorno (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`).
* Cliente OpenSSH (`ssh` y `scp`).

### 2.2 Estructura de Directorios

```text
Despliegue-ec2/
├── db-scripts/
│   ├── init-mongodb.js
│   └── init-sqlserver-rds.sql
├── k8s/
│   ├── 01-namespace.yaml
│   ├── 02-configmap.yaml
│   ├── 03-secret.yaml
│   ├── 04-backend-deployment.yaml
│   ├── 05-backend-service.yaml
│   ├── 06-frontend-deployment.yaml
│   ├── 07-frontend-service.yaml
│   ├── 13-backend-ba-deployment.yaml
│   ├── 14-backend-ba-service.yaml
│   └── observability/
│       ├── 01-kafka.yaml
│       ├── 02-kafka-exporter.yaml
│       └── 03-event-consumer-hpa.yaml
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   └── keys/                  (generado automáticamente por Terraform)
├── deploy-all.sh
├── deploy-observability.sh
├── backup-to-s3.sh
└── .gitignore
```

---

## 3. Aprovisionamiento de Infraestructura con Terraform

### 3.1 Recursos Declarados

El archivo `terraform/main.tf` automatiza la creación de:

1. **Pares de llaves RSA de 4096 bits:** Una llave `.pem` independiente por cada instancia EC2 almacenada localmente en `terraform/keys/` con permisos restringidos (`0400`).
2. **Grupos de seguridad:** Reglas estrictas entre `sg_k3s`, `sg_mongodb` y `sg_rds`. El grupo `sg_k3s` habilita comunicación interna completa (`self = true`) para el correcto funcionamiento de Flannel VXLAN y CoreDNS.
3. **Instancia RDS SQL Server Express:** Desplegada en modo privado (`publicly_accessible = false`) con almacenamiento `gp2` de 20 GB.
4. **Instancia EC2 MongoDB 7.0:** Configurada mediante `user_data` para instalar `mongodb-org`, crear el usuario administrador en la base `admin`, habilitar la escucha en `0.0.0.0` y activar la autenticación (`security.authorization: enabled`).
5. **Clúster K3s (Master y 4 Workers):** El Master instala K3s con un token compartido (`var.k3s_token`) y prepara el archivo `~/.kube/config`. Los Workers esperan la apertura del puerto `6443` del Master y se unen automáticamente aplicando su etiqueta `node-role`.

### 3.2 Ejecución del Aprovisionamiento

Desde la carpeta `Despliegue-ec2/terraform`:

```powershell
terraform init
terraform validate
terraform plan
terraform apply
```

Al confirmar con `yes`, Terraform entrega las salidas necesarias para el despliegue posterior:

* `master_public_ip`: IP pública del nodo Master K3s.
* `mongodb_private_ip`: IP privada de la instancia EC2 de MongoDB.
* `rds_endpoint`: Endpoint privado de Amazon RDS SQL Server.
* `frontend_url`: URL pública del aplicativo (`http://<master_public_ip>:30080`).

Terraform espera por SSH a que cloud-init termine sin errores en el Master y los Workers, y verifica que K3s esté activo y que los cinco nodos estén `Ready`. Por ello, el equipo que ejecuta Terraform debe poder conectarse por SSH a las IP públicas de las instancias usando las llaves generadas.

[Insertar captura de pantalla: Salida de `terraform apply` mostrando los Outputs]

---

## 4. Despliegue de la Aplicación y Bases de Datos en K3s

### 4.1 Transferencia de Manifiestos y Scripts al Master

Desde la raíz del proyecto (`Despliegue-ec2/`):

```powershell
scp -i terraform/keys/key-master.pem -r k8s db-scripts deploy-all.sh deploy-observability.sh backup-to-s3.sh ubuntu@<MASTER_PUBLIC_IP>:~/
ssh -i terraform/keys/key-master.pem ubuntu@<MASTER_PUBLIC_IP>
```

### 4.2 Verificación de Nodos del Clúster

Dentro del Master, verificar que los 5 nodos figuren en estado `Ready` con sus respectivas etiquetas:

```bash
kubectl get nodes --show-labels
```

[Insertar captura de pantalla: Salida de `kubectl get nodes` con los 5 nodos en estado Ready]

### 4.3 Ejecución de `deploy-all.sh`

El script `deploy-all.sh` ejecuta el flujo completo de inicialización:

1. Verifica disponibilidad del puerto `27017` en MongoDB, instala `mongosh` si no existe y carga las colecciones maestras (`ubigeo`, `categoria`, `producto`, `cliente`, `almacen`, `metodo_pago`) desde `db-scripts/init-mongodb.js`.
2. Instala `sqlcmd` y ejecuta `db-scripts/init-sqlserver-rds.sql` sobre RDS para crear la base `BodegaPeiranoDBF` y sus tablas iniciales.
3. Sustituye los marcadores `__RDS_ENDPOINT__` y `__MONGO_PRIVATE_IP__` dentro de `02-configmap.yaml` y `03-secret.yaml`.
4. Aplica los manifiestos de Kubernetes en el namespace `bodega-app`.

Comandos de ejecución en el Master:

```bash
sed -i 's/\r$//' ~/deploy-all.sh ~/deploy-observability.sh
bash ~/deploy-all.sh <RDS_ENDPOINT> <MONGO_PRIVATE_IP>
```

Verificación de estado de pods y servicios:

```bash
kubectl get pods -n bodega-app -o wide
kubectl get svc -n bodega-app
```

Todos los pods (`frontend-deployment`, `backend-deployment` y `backend-ba-deployment`) deben alcanzar el estado `1/1 Running`, distribuidos en sus workers designados.

### 4.4 Exposición Temporal de Swagger (Opcional para Pruebas)

Para inspeccionar la documentación OpenAPI/Swagger de ambos backends desde el navegador sin afectar el DNS interno (`ClusterIP`), se puede cambiar temporalmente el tipo de servicio a `NodePort`:

```bash
kubectl patch svc backend-ba-service -n bodega-app -p '{"spec":{"type":"NodePort","ports":[{"protocol":"TCP","port":8000,"targetPort":8000,"nodePort":30800}]}}'
kubectl patch svc backend-service -n bodega-app -p '{"spec":{"type":"NodePort","ports":[{"protocol":"TCP","port":8085,"targetPort":8085,"nodePort":30885}]}}'
```

* Frontend: `http://<MASTER_PUBLIC_IP>:30080`
* Swagger Backend FastAPI: `http://<MASTER_PUBLIC_IP>:30800/docs`
* Swagger Backend Spring Boot: `http://<MASTER_PUBLIC_IP>:30885/swagger-ui/index.html`

[Insertar captura de pantalla: `kubectl get pods -n bodega-app -o wide` y acceso al Frontend]

---

## 5. Integración de Apache Kafka, Prometheus y Grafana

### 5.1 Componentes Desplegados

Los manifiestos en `k8s/observability/` y el script `deploy-observability.sh` despliegan las siguientes piezas sobre `observability-worker`:

1. **Prometheus y Grafana (`kube-prometheus-stack` vía Helm):** Se instalan en el namespace `monitoring`. Prometheus recolecta métricas de nodos (`node-exporter`), estado de objetos de Kubernetes (`kube-state-metrics`), consumo de contenedores (`cAdvisor`/`kubelet`) y exportadores personalizados mediante `ServiceMonitor`. Grafana se expone en el `NodePort 30300` y Prometheus en el `NodePort 30900`.
2. **Apache Kafka (`01-kafka.yaml`):** Broker en modo KRaft accesible internamente en `kafka-service.bodega-app.svc.cluster.local:9092`. El script crea el tópico `bodega-eventos` con **4 particiones** y factor de replicación 1 para permitir el consumo paralelo al escalar réplicas.
3. **Kafka Exporter (`02-kafka-exporter.yaml`):** Conecta contra `kafka-service:9092`, expone métricas en formato Prometheus por el puerto `9308` y registra un `ServiceMonitor` (`kafka-exporter-monitor`) con intervalo de raspado de 15 segundos.
4. **Event Consumer y HPA (`03-event-consumer-hpa.yaml`):** Servicio consumidor en Python (`kafka-python-ng`) suscrito al tópico `bodega-eventos` bajo el grupo `bodega-analytics-group`. Cuenta con un `HorizontalPodAutoscaler` (`autoscaling/v2`) configurado con un mínimo de 1 réplica, máximo de 4 réplicas y objetivo de utilización de CPU promedio del 50%.

### 5.2 Instalación Automatizada

En el Master K3s (después de haber finalizado `deploy-all.sh`):

```bash
bash ~/deploy-observability.sh
```

Verificación de recursos desplegados:

```bash
kubectl get pods -n monitoring -o wide
kubectl get pods -n bodega-app -l 'app in (kafka,kafka-exporter,event-consumer)' -o wide
kubectl get hpa -n bodega-app
```

### 5.3 Validación de Prometheus

1. Acceder a `http://<MASTER_PUBLIC_IP>:30900`.
2. Navegar a **Status > Targets** y comprobar que aparezcan en estado `UP`:
   * Los 5 endpoints de `node-exporter` (Master y 4 Workers).
   * `kube-state-metrics` y `kubelet`.
   * `serviceMonitor/monitoring/kafka-exporter-monitor/0`.
3. En la pestaña **Graph**, ejecutar la consulta `kafka_brokers` y verificar que retorne `1`.

[Insertar captura de pantalla: Targets en estado UP en Prometheus]

### 5.4 Configuración de Dashboards en Grafana

1. Acceder a `http://<MASTER_PUBLIC_IP>:30300` con las credenciales configuradas (`admin` / `AdminBodega2026!`).
2. **Dashboards de recursos del clúster y red (precargados):**
   * `Kubernetes / Compute Resources / Cluster`: Consumo total de CPU y memoria RAM.
   * `Kubernetes / Compute Resources / Namespace (Pods)`: Filtrado por `namespace = bodega-app` para visualizar consumo individual por servicio.
   * `Kubernetes / Networking / Namespace (Pods)`: Filtrado por `namespace = bodega-app` para tráfico RX/TX en tiempo real.
3. **Importación del Dashboard de Apache Kafka:**
   * Ir a **Dashboards > New > Import**.
   * Ingresar el ID `7589` (*Kafka Exporter Overview*) y hacer clic en **Load**.
   * Seleccionar el Data Source `Prometheus` y presionar **Import**.
   * Configurar el rango temporal en `Last 15 minutes` y la actualización automática cada `5s`.

### 5.5 Consultas PromQL de Referencia

Para consolidar las métricas críticas del clúster y de Kafka en un panel unificado, se emplean las siguientes consultas:

| Indicador | Consulta PromQL |
| :--- | :--- |
| Uso de CPU por pod en `bodega-app` | `sum(rate(container_cpu_usage_seconds_total{namespace="bodega-app", container!=""}[1m])) by (pod)` |
| Memoria RAM asignada (`working_set`) | `sum(container_memory_working_set_bytes{namespace="bodega-app", container!=""}) by (pod)` |
| Tráfico de red recibido (RX) | `sum(rate(container_network_receive_bytes_total{namespace="bodega-app"}[1m])) by (pod)` |
| Reinicios acumulados de contenedores | `sum(kube_pod_container_status_restarts_total{namespace="bodega-app"}) by (pod)` |
| Mensajes entrantes por segundo en Kafka | `sum(rate(kafka_topic_partition_current_offset{topic="bodega-eventos"}[1m]))` |
| Acumulación de mensajes (Consumer Lag) | `sum(kafka_consumergroup_lag{consumergroup="bodega-analytics-group"})` |

[Insertar captura de pantalla: Dashboards de Grafana en estado nominal (Recursos K8s y Kafka Overview)]

---

## 6. Respaldos Automatizados hacia Amazon S3

El script `backup-to-s3.sh` se ejecuta desde el Master K3s aprovechando el perfil IAM `LabInstanceProfile` de la instancia:

* **MongoDB:** Genera un volcado comprimido con `mongodump --archive --gzip` (`.archive.gz`).
* **RDS SQL Server:** Exporta esquema y datos mediante `sqlpackage /Action:Export` en formato `.bacpac`.
* **Carga a S3:** Sube ambos artefactos con marca de tiempo a `s3://<BUCKET>/backups/<FECHA>/` y elimina los archivos temporales locales.

```bash
bash ~/backup-to-s3.sh <RDS_ENDPOINT> <MONGO_PRIVATE_IP> <S3_BUCKET>
```

---

## 7. Análisis de Inyección de Fallas y Resolución

Con el clúster en operación estable y Grafana registrando métricas cada 5 segundos, se provocaron tres escenarios de falla controlados para evaluar la capacidad de autorrecuperación, auto-escalamiento y observabilidad del sistema.

---

### Escenario 1: Caída de Pod Crítico y Agotamiento de Memoria (`OOMKilled`)

#### Descripción del Problema Provocado
Se evaluaron dos tipos de falla a nivel de contenedor en el namespace `bodega-app`:
1. **Eliminación abrupta de un pod crítico:** Se forzó la terminación inmediata de una de las dos réplicas activas de `backend-deployment` sin periodo de gracia (`--grace-period=0`).
2. **Simulación de fuga o exceso de memoria (`OOMKilled`):** Se desplegó un contenedor de prueba (`oom-test`) con un límite estricto de `64Mi` ejecutando `stress --vm 1 --vm-bytes 150M` para superar el umbral permitido por el kernel.

Comandos ejecutados:

```bash
# Parte A: Eliminacion forzada de pod del backend
POD_BACKEND=$(kubectl get pod -n bodega-app -l app=backend -o jsonpath="{.items[0].metadata.name}")
kubectl delete pod -n bodega-app "$POD_BACKEND" --force --grace-period=0

# Parte B: Simulacion de OOMKilled mediante manifiesto inline
cat << 'EOF' | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: oom-test
  namespace: bodega-app
spec:
  restartPolicy: Always
  containers:
    - name: stress
      image: polinux/stress
      command: ["stress"]
      args: ["--vm", "1", "--vm-bytes", "150M", "--vm-hang", "1"]
      resources:
        requests:
          memory: "32Mi"
        limits:
          memory: "64Mi"
EOF

kubectl get pod oom-test -n bodega-app
kubectl describe pod oom-test -n bodega-app | grep -E "Reason:|Exit Code:|Restart Count:"
```

#### Métricas y Comportamiento Observados en Grafana y Kubernetes
* **Parte A:** Al eliminar el pod, el `ReplicaSet` detectó de inmediato la desviación del estado deseado (1/2 réplicas) y programó un pod de reemplazo en `backend-worker`. En Grafana (`Compute Resources / Namespace (Pods)`), la serie temporal del pod antiguo desapareció mientras se registró un pico temporal de CPU durante el arranque de Spring Boot en el pod nuevo. El frontend continuó operativo al enrutarse las peticiones hacia la segunda réplica sana.
* **Parte B:** El pod `oom-test` alcanzó el límite de 64 MiB en pocos segundos. En `kubectl describe pod` se registró `Reason: OOMKilled` y `Exit Code: 137`, evolucionando posteriormente a `CrashLoopBackOff` con el contador `RESTARTS` incrementándose progresivamente. En Grafana se observó una gráfica en diente de sierra tocando el techo de 64 MiB acompañada del aumento en la métrica `kube_pod_container_status_restarts_total`.

[Insertar captura de pantalla: Terminal con `OOMKilled` / `Exit Code: 137` y gráfica de memoria/reinicios en Grafana]

#### Causa Raíz
* En la caída de pod, la pérdida repentina del proceso contenedor dejó una réplica fuera de servicio.
* En el fallo `OOMKilled`, el subsistema `cgroups` de Linux detectó que el proceso intentó asignar 150 MiB por encima del límite configurado en `resources.limits.memory` (`64Mi`), invocando al OOM Killer del kernel (`SIGKILL`, código 137).

#### Solución Técnica Aplicada
* Para la caída del servicio, el mecanismo de reconciliación declarativa de Kubernetes restauró automáticamente las 2 réplicas configuradas; mantener al menos 2 réplicas evita tiempo de inactividad ante fallos de un pod individual.
* Para un escenario real de `OOMKilled`, la resolución consiste en perfilar el consumo real de la aplicación, ajustar `requests.memory` y `limits.memory` en el Deployment (por ejemplo, incrementando el límite sobre el consumo pico más un margen del 25-30%) y optimizar el uso de memoria del proceso (como `-Xmx` en la JVM). Finalizada la prueba, se eliminó el pod de estrés:

```bash
kubectl delete pod oom-test -n bodega-app
```

---

### Escenario 2: Saturación en Apache Kafka (Consumer Lag) y Auto-escalamiento (HPA)

#### Descripción del Problema Provocado
Se simuló un pico súbito de tráfico de eventos inyectando una ráfaga de 20,000 mensajes hacia el tópico `bodega-eventos` (4 particiones), superando la capacidad de procesamiento de una sola instancia de `event-consumer-deployment`.

Comandos ejecutados:

```bash
# Monitoreo en terminal 1
watch -n 2 "kubectl get hpa -n bodega-app; echo '---'; kubectl get pods -n bodega-app -l app=event-consumer"

# Inyeccion de carga en terminal 2
KAFKA_POD=$(kubectl get pod -n bodega-app -l app=kafka -o jsonpath="{.items[0].metadata.name}")
kubectl exec -n bodega-app "$KAFKA_POD" -- \
  /opt/kafka/bin/kafka-producer-perf-test.sh \
  --topic bodega-eventos \
  --num-records 20000 \
  --record-size 256 \
  --throughput -1 \
  --producer-props bootstrap.servers=localhost:9092
```

#### Métricas y Comportamiento Observados en Grafana y Kubernetes
1. **Fase de saturación (0 a 30 segundos):** En el dashboard *Kafka Exporter Overview* (ID `7589`), el panel *Message in per second* mostró un pico pronunciado y el panel *Lag by Consumer Group* para `bodega-analytics-group` escaló abruptamente a miles de mensajes pendientes. Simultáneamente, el único pod consumidor saturó su cuota de CPU superando el 100% de su `request` (`100m`).
2. **Fase de auto-escalamiento (30 a 60 segundos):** `kubectl get hpa -n bodega-app` reflejó un porcentaje de CPU superior al umbral objetivo del 50%. El controlador HPA incrementó las réplicas de `event-consumer-deployment` de `1` a `4`.
3. **Fase de recuperación:** Kafka rebalanceó automáticamente el grupo `bodega-analytics-group`, asignando una de las 4 particiones a cada pod consumidor. En Grafana se evidenció un aumento proporcional en *Message consume per second* y un descenso continuo del *Consumer Lag* hasta llegar nuevamente a `0`. Tras 60 segundos sin carga adicional (`scaleDown.stabilizationWindowSeconds: 60`), el HPA redujo gradualmente las réplicas de vuelta a `1`.

[Insertar captura de pantalla: Pico de Consumer Lag y caída a 0 en Grafana ID 7589]
[Insertar captura de pantalla: Salida de `kubectl get hpa` mostrando el escalamiento a 4 réplicas]

#### Causa Raíz
La tasa de producción de eventos superó ampliamente la tasa de procesamiento de un único consumidor secuencial, generando acumulación de mensajes no leídos (*consumer lag*) y saturación de CPU en el pod encargado del procesamiento.

#### Solución Técnica Aplicada
La arquitectura resolvió el cuello de botella mediante dos factores complementarios:
1. **Particionamiento del tópico:** Configurar `bodega-eventos` con 4 particiones permitió paralelizar el consumo hasta 4 consumidores simultáneos dentro del mismo *consumer group* (un tópico de 1 sola partición habría dejado inactivas a las réplicas adicionales).
2. **Auto-escalamiento horizontal (`HorizontalPodAutoscaler`):** Configurar límites y solicitudes de CPU precisas (`requests: 100m`, `limits: 300m`) junto con una política de escalado reactiva (`averageUtilization: 50%`, `maxReplicas: 4`) permitió absorber el pico de mensajes sin intervención manual y liberar recursos al normalizarse la carga.

---

### Escenario 3: Fallo de Red hacia la Base de Datos (MongoDB)

#### Descripción del Problema Provocado
Se simuló una pérdida total de conectividad entre `backend-deployment` y la instancia de MongoDB (`puerto 27017`) para observar el impacto sobre los endpoints transaccionales y el comportamiento de los logs y métricas de red.

Comandos ejecutados:

```bash
# Inyeccion de falla mediante NetworkPolicy bloqueando trafico saliente hacia la VPC
cat << 'EOF' | kubectl apply -f -
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: falla-bloqueo-mongodb
  namespace: bodega-app
spec:
  podSelector:
    matchLabels:
      app: backend
  policyTypes:
    - Egress
  egress:
    - to:
        - ipBlock:
            cidr: 0.0.0.0/0
            except:
              - 172.31.0.0/16
EOF

# Validacion del fallo en endpoints y logs
curl -i -m 10 http://localhost:30080/api/productos
kubectl logs -n bodega-app deployment/backend-deployment --tail=30
```

*(Alternativa aplicada cuando las conexiones TCP persistentes del pool permanecen abiertas: detención controlada del servicio en la EC2 de MongoDB con `sudo systemctl stop mongod`).*

#### Métricas y Comportamiento Observados en Grafana y Kubernetes
* Las peticiones HTTP hacia los endpoints dependientes de MongoDB experimentaron un incremento inmediato de latencia hasta expirar por timeout o responder con errores HTTP `500 Internal Server Error`.
* En los logs de `backend-deployment` se registraron excepciones del driver reactivo de MongoDB (`MongoTimeoutException` / `MongoSocketOpenException: Exception opening socket`).
* En Grafana (`Kubernetes / Networking / Namespace (Pods)`), el tráfico de transmisión/recepción del `backend` hacia el segmento privado de base de datos cayó abruptamente a cero mientras los pods permanecieron vivos sin reiniciar de inmediato.

[Insertar captura de pantalla: Logs de Spring Boot con `MongoTimeoutException` y caída de tráfico de red en Grafana]

#### Causa Raíz
El bloqueo de red a nivel de egresos (o la caída del servicio `mongod`) impidió que el pool de conexiones de Spring Boot estableciera o renovara sesiones TCP contra el puerto `27017` de la instancia de MongoDB, provocando agotamiento del tiempo de espera de selección de servidor (`serverSelectionTimeoutMS`).

#### Solución Técnica Aplicada
1. **Restauración inmediata de la conectividad:** Se eliminó la política restrictiva (o se reinició el servicio `mongod` en la instancia de base de datos):

```bash
kubectl delete networkpolicy falla-bloqueo-mongodb -n bodega-app
```

2. **Validación de reconexión:** El driver reactivo de MongoDB en Spring Boot restableció automáticamente el pool de conexiones sin requerir reinicio manual de los pods. Al repetir `curl -i http://localhost:30080/api/productos`, el servicio volvió a responder `200 OK` y las gráficas de red en Grafana recuperaron el flujo normal.
3. **Recomendación preventiva:** Mantener configurados `readinessProbes` conectados a los endpoints de salud de Spring Boot Actuator (`/actuator/health/readiness`) para retirar automáticamente del balanceador a los pods incapaces de alcanzar dependencias críticas, y limitar `serverSelectionTimeoutMS` para evitar hilos bloqueados por tiempos prolongados.

---

## 8. Limpieza del Entorno

Al finalizar la sesión de pruebas y tras verificar los respaldos en S3, se destruyen todos los recursos aprovisionados desde la estación local (`Despliegue-ec2/terraform`):

```powershell
terraform destroy
```

El proceso elimina todas las instancias EC2, la instancia RDS SQL Server, los Security Groups y los pares de llaves generados, dejando la cuenta de AWS sin cargos residuales.
