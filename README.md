# DevOps Course — Homeworks (`tasks-app`)

Единый проект **Tasks API** (FastAPI + PostgreSQL, 12-factor) для сдачи домашних заданий курса DevOps:

1. **ДЗ DevSecOps (10 б.)** — `.github/workflows/secops-ci.yml`
2. **ДЗ Kubernetes на k3s (30 б.)** — `helm/tasks-app/` + `k8s/`
3. **ДЗ Наблюдаемость / OpenTelemetry (20 б.)** — `observability/`
4. **ДЗ IaC: Terraform (libvirt) + Ansible (Nginx) (25 б.)** — `iac/`

---

## 1. DevSecOps CI/CD (`.github/workflows/secops-ci.yml`)

На каждый `push` / `pull_request` в `main` выполняются проверки безопасности:
- **Secret Scanning (Gitleaks):** поиск утечек секретов и ключей в коде и истории коммитов (`gitleaks/gitleaks-action@v2`).
- **Dockerfile Linting (Hadolint):** проверка best practices Dockerfile (`hadolint/hadolint-action@v3.1.0`).
- **Source SCA & Secrets (Trivy FS):** сканирование зависимостей (`requirements.txt`) и исходников на уязвимости `CRITICAL/HIGH`.
- **Binary SCA / Container Scanning (Trivy Image):** сборка Docker-образа, сканирование на `CRITICAL/HIGH`, сохранение SARIF-отчёта в артефакты и quality gate (`exit-code: 1`).

---

## 2. Kubernetes на k3s + CloudNativePG + Бэкапы + Helm (`k8s/`, `helm/tasks-app/`)

Кластер развёрнут на локальной Linux VM (Lima) с нативным **k3s**:
- **CloudNativePG (CNPG)** — кластер `pg-tasks` из 2 инстансов (**1 primary + 1 replica**).
- **Бэкапы БД** — `plugin-barman-cloud` + **MinIO** (S3-хранилище, бакет `backups`) + `ObjectStore` (`minio-store`) + `ScheduledBackup` (`pg-tasks-daily`, `immediate: true`) + манифест восстановления `k8s/pg-restore.yaml`.
- **Helm-чарт** (`helm/tasks-app/`) — разворачивает CNPG Cluster, ScheduledBackup, Deployment и Service.
- **Несколько инстансов приложения** — `replicaCount: 3` с `livenessProbe` / `readinessProbe` на `/health`.

### Запуск с нуля
```bash
# 1. Поднять k3s в Lima VM
limactl start --name=k3s --cpus=4 --memory=4 --disk=20 template:k3s
export KUBECONFIG="$HOME/.lima/k3s/copied-from-guest/kubeconfig.yaml"

# 2. Собрать и импортировать образ в k3s
docker build -t tasks-app:1.0.0 .
docker save tasks-app:1.0.0 | limactl shell k3s sudo k3s ctr images import -

# 3. Установить CNPG, cert-manager, barman-cloud, MinIO, ObjectStore и Helm-чарт
./k8s/setup-k3s.sh
```

### Команды для демонстрации на паре
```bash
export KUBECONFIG="$HOME/.lima/k3s/copied-from-guest/kubeconfig.yaml"

# Нода k3s
kubectl get nodes -o wide

# Helm-релиз
helm list

# Поды: 3 инстанса приложения + 2 инстанса CNPG (primary + replica) + MinIO
kubectl get pods -o wide

# Статус CNPG кластера (мастер и реплика)
kubectl get cluster pg-tasks
kubectl get pods -l cnpg.io/cluster=pg-tasks -L cnpg.io/instanceRole

# Статус бэкапов в MinIO
kubectl get objectstore,scheduledbackup,backup

# Проверка API через port-forward (в отдельном терминале)
kubectl port-forward svc/tasks-tasks-app 8080:8000
curl http://localhost:8080/health
curl -X POST http://localhost:8080/tasks -H 'Content-Type: application/json' -d '{"title":"Demo in k3s"}'
curl http://localhost:8080/tasks
```

---

## 3. Наблюдаемость / OpenTelemetry (`observability/`)

Полный стек наблюдаемости в `observability/docker-compose.yml`:
- **Metrics:** приложение отдаёт `/metrics` (`http_requests_total`, `http_request_duration_seconds`, `tasks_created_total`, `tasks_active_count`) → **Prometheus** → **Grafana** (автопровиженинг дашборда `Tasks API — Observability (RED + Logs)`).
- **Logs:** structured JSON-логи с `trace_id` в stdout → **Promtail** → **Grafana Loki** (отображаются прямо в Grafana с кликабельным переходом по `trace_id` в Jaeger).
- **Traces:** OpenTelemetry (FastAPI + SQLAlchemy auto-instrumentation) → **Jaeger** (OTLP HTTP `4318`).

### Запуск и проверка
```bash
cd observability
docker compose up -d --build

# Сгенерировать тестовый трафик (успешные запросы + 500 ошибка)
curl http://localhost:8000/health
curl -X POST http://localhost:8000/tasks -H 'Content-Type: application/json' -d '{"title":"Check OTel"}'
curl http://localhost:8000/tasks
curl http://localhost:8000/error-demo
```

UI-интерфейсы:
- **Tasks API (Swagger):** http://localhost:8000/docs
- **Grafana (Metrics + Logs):** http://localhost:3000/d/tasks-observability (вход без пароля или `admin`/`admin`)
- **Prometheus:** http://localhost:9090
- **Jaeger (Traces):** http://localhost:16686

---

## 4. IaC: Terraform (libvirt) + Ansible (Nginx) (`iac/`)

- **Terraform (`iac/terraform/`)** с провайдером `dmacvicar/libvirt` (`0.8.3`) создаёт виртуальную машину `iac-web-vm` с cloud-init (SSH-ключ + пользователь `ubuntu`) и автоматически генерирует `iac/ansible/inventory.ini` с её IP-адресом.
- **Ansible (`iac/ansible/nginx.yaml`)** подключается по SSH к созданной VM, устанавливает `nginx`, разворачивает кастомную HTML-страницу (`templates/index.html`) и конфиг сайта (`templates/site.conf`), валидирует конфиг (`nginx -t`), перезагружает сервис и проверяет ответ `HTTP 200`.

### Запуск локально (внутри Linux VM `iac-host` с KVM на Apple Silicon)
```bash
# 1. Зайти в Linux VM с libvirt/KVM, Terraform и Ansible
limactl shell iac-host

# 2. Создать VM через Terraform
cd /Users/kamilzakirov/.t3/scratch/2026-12-15-https-docs-google-com-spreadsheets-08de4f85/devops-hw/iac/terraform
terraform init
terraform apply -auto-approve
terraform output

# 3. Проверить VM в libvirt
sudo virsh list --all

# 4. Развернуть Nginx с HTML-страницей через Ansible
cd ../ansible
ansible-playbook nginx.yaml

# 5. Проверить HTTP-ответ от созданной VM
curl http://$(terraform -chdir=../terraform output -raw vm_ip)
```
