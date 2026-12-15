# Шпаргалка для защиты всех 4 ДЗ (DevOps)

Репозиторий со всем кодом: `https://github.com/4okoboi/devops-course-hw`  
Рабочая папка на Mac: `~/Projects/devops-hw`

Порядок разделов ниже совпадает с хронологией курса и колонками в таблице баллов *(ДЗ 1 Dokku пропущено из-за штрафа)*:
1. **ДЗ 2 — Наблюдаемость / OpenTelemetry** *(20 б.)*
2. **ДЗ 3 — Kubernetes на k3s + CNPG + Бэкапы + Helm** *(30 б.)*
3. **ДЗ 4 — DevSecOps** *(10 б.)*
4. **ДЗ 5 — IaC: Terraform (libvirt) + Ansible (Nginx)** *(25 б.)*

Все ДЗ (кроме IaC) сделаны на одном **12-factor** сервисе **Tasks API** (FastAPI + PostgreSQL + Dockerfile + `/health` + `/metrics` + JSON-логи в stdout + OpenTelemetry).

---

## 1. ДЗ 2 — Наблюдаемость / OpenTelemetry (20 баллов)

### Подготовка перед показом
```bash
cd ~/Projects/devops-hw/observability

# Обычный запуск (если остановлены):
docker compose up -d

# Полный сброс старых метрик, логов, трейсов и БД (перед защитой):
docker compose down -v && docker compose up -d
```
Сгенерировать живой трафик прямо перед/во время показа:
```bash
curl -s http://localhost:8000/health
curl -s -X POST http://localhost:8000/tasks -H 'Content-Type: application/json' -d '{"title":"Buy milk","description":"Demo task"}'
curl -s http://localhost:8000/tasks
curl -s http://localhost:8000/error-demo   # вызовет 500 для графика ошибок и красного трейса
```

### Что открыть в браузере
1. **Grafana (Metrics + Logs):** `http://localhost:3000/d/tasks-observability` (вход без пароля или `admin`/`admin`)
2. **Jaeger (Traces):** `http://localhost:16686` → выбрать сервис `tasks-app` → Find Traces (показать обычный `POST /tasks` со спанами SQL-запросов в PostgreSQL и ошибочный `GET /error-demo`)
3. **Prometheus:** `http://localhost:9090` (вкладка **Status → Targets** = `UP`, запрос `http_requests_total`)
4. **Swagger API:** `http://localhost:8000/docs`

### Что рассказать (1–2 минуты)
> «Весь стек наблюдаемости упакован в `observability/docker-compose.yml` и закрывает все 3 столпа observability:
> 1. **Metrics:** приложение экспортирует метрики в формате Prometheus на `/metrics` (`http_requests_total`, `http_request_duration_seconds`, `tasks_created_total`, `tasks_active_count`). Prometheus по pull-модели скрейпит их каждые 5 секунд (обращается по Docker DNS к `tasks-app:8000/metrics`), а Grafana через provisioning автоматически поднимает готовый RED-дашборд (статус UP, RPS, Latency p95/p99, коды ответов, 5xx error rate).
> 2. **Logs:** приложение пишет structured JSON-логи в `stdout` с добавлением `trace_id` текущего OpenTelemetry-спана. Promtail собирает логи контейнера через `/var/run/docker.sock` (по лейблу `logging=promtail`) и отправляет в **Grafana Loki**, они выводятся прямо в дашборде Grafana — и по `trace_id` можно сразу провалиться в трейс в Jaeger.
> 3. **Traces:** подключён **OpenTelemetry SDK** с автоинструментацией FastAPI и SQLAlchemy, спаны отправляются по OTLP HTTP в **Jaeger** — видно весь путь запроса включая SQL-запросы к PostgreSQL и 500-е ошибки.»

### Возможные вопросы преподавателя
- **Чем Monitoring отличается от Observability?**  
  Мониторинг реактивен (отвечает на вопрос *«работает ли система?»* по заранее заданным метрикам/алертам). Observability проактивна — позволяет понять *«почему сломалось?»* по неизвестным заранее причинам за счёт связки метрик, логов и распределённых трейсов.
- **Что такое RED-метрики?**  
  **R**ate (RPS — количество запросов), **E**rrors (процент/число ошибок), **D**uration (задержка ответа, обычно p95/p99 через Histogram).
- **Типы метрик в Prometheus?**  
  `Counter` (только растёт, например `http_requests_total`), `Gauge` (может расти и падать, например `tasks_active_count`), `Histogram` (распределение по бакетам для квантилей latency p95/p99), `Summary` (квантили на клиенте).
- **Как сервисы находят друг друга в Docker Compose?**  
  Через встроенный Docker DNS в общей сети `observability_default` по именам сервисов (`tasks-app:8000`, `postgres:5432`, `loki:3100`, `jaeger:4318`).

*(После показа можно остановить, чтобы не греть Мак: `docker compose stop`.)*

---

## 2. ДЗ 3 — Kubernetes на k3s + CNPG + Бэкапы + Helm (30 баллов: 20 + 10 за k3s)

### Подготовка перед показом
```bash
limactl start k3s
export KUBECONFIG="$HOME/.lima/k3s/copied-from-guest/kubeconfig.yaml"
```

### Команды для лайв-демонстрации
```bash
# 1. Показать, что это полноценный k3s в Linux VM
kubectl get nodes -o wide

# 2. Показать Helm-релиз
helm list

# 3. Показать все поды (3 инстанса приложения + 2 Postgres + MinIO)
kubectl get pods -o wide

# 4. Показать CNPG кластер и роли (primary + replica)
kubectl get cluster pg-tasks
kubectl get pods -l cnpg.io/cluster=pg-tasks -L cnpg.io/instanceRole

# 5. Показать настроенные бэкапы в MinIO (ObjectStore + ScheduledBackup + завершённый Backup)
kubectl get objectstore,scheduledbackup,backup

# 6. Проверить работу приложения (в отдельном терминале)
kubectl port-forward svc/tasks-tasks-app 8080:8000
curl http://localhost:8080/health
curl -X POST http://localhost:8080/tasks -H 'Content-Type: application/json' -d '{"title":"Task in k3s"}'
curl http://localhost:8080/tasks
```

### Что рассказать (1–2 минуты)
> «Дальше это же приложение я перенёс в нативный кластер **k3s** в локальной Linux VM (через Lima) и упаковал деплой в свой **Helm-чарт** (`helm/tasks-app/`).
> - Приложение запущено в **3 репликах** (`replicaCount: 3`), настроены `livenessProbe` и `readinessProbe` на `/health`, креды к БД берутся из секрета `pg-tasks-app`, который автоматически создаёт CNPG, а подключение идёт через сервис `pg-tasks-rw`.
> - База данных развёрнута через оператор **CloudNativePG (CNPG)** — кластер `pg-tasks` из **2 инстансов: 1 primary (мастер) и 1 replica**.
> - Для бэкапов установлены **cert-manager** и **plugin-barman-cloud**, в кластере поднят **MinIO** (S3-хранилище с бакетом `backups`), описан ресурс `ObjectStore` (`minio-store`), включён WAL-архивинг и `ScheduledBackup` (`immediate: true` — бэкап выполнен, статус `completed`). Также подготовлен манифест восстановления `k8s/pg-restore.yaml`.»

### Возможные вопросы преподавателя
- **Чем Deployment отличается от StatefulSet (и зачем CNPG)?**  
  `Deployment` — для stateless-приложений (поды взаимозаменяемы, без постоянного хранилища). `StatefulSet` — для stateful-нагрузок (стабильные имена, PVC, порядок запуска). Но для PostgreSQL одного StatefulSet мало — нужен оператор **CloudNativePG**, который сам управляет репликацией, автоматическим failover (переключением мастера), TLS-сертификатами и бэкапами.
- **Чем отличаются `pg-tasks-rw` и `pg-tasks-ro`?**  
  `-rw` всегда указывает на текущий `primary` (чтение и запись), `-ro` балансирует read-only запросы по репликам.
- **Зачем `livenessProbe` и `readinessProbe`?**  
  `readinessProbe` говорит Kubernetes, готов ли под принимать трафик через Service; `livenessProbe` проверяет, жив ли процесс, и перезапускает контейнер при зависании.
- **Зачем Helm?**  
  Пакетный менеджер для Kubernetes: позволяет шаблонизировать манифесты, выносить параметры в `values.yaml` и версионировать релизы (`helm upgrade`, `helm rollback`).

*(После показа можно остановить VM: `limactl stop k3s`.)*

---

## 3. ДЗ 4 — DevSecOps (10 баллов)

### Что открыть на экране
1. Вкладка **Actions** в `https://github.com/4okoboi/devops-course-hw/actions`
2. Файл `.github/workflows/secops-ci.yml` и `Dockerfile`

### Что рассказать (30–60 секунд)
> «Чтобы это приложение безопасно собиралось, я реализовал Shift-left подход безопасности в GitHub Actions — проверки запускаются автоматически на каждый push и PR в `main`:
> 1. **Gitleaks** — проверяет код и историю коммитов на утечки секретов и токенов.
> 2. **Hadolint** — линтер для `Dockerfile` (проверяет best practices: non-root пользователь, `--no-cache-dir`, очистка кэша apt и т.д.).
> 3. **Trivy FS (Source SCA)** — сканирует зависимости и исходники на уязвимости `CRITICAL/HIGH` и секреты до сборки.
> 4. **Trivy Image (Binary SCA / Container Scanning)** — после `docker build` сканирует собранный Docker-образ, выгружает SARIF-отчёт в артефакты и роняет пайплайн (`exit-code: 1`), если есть исправляемые `CRITICAL/HIGH` CVE.
>
> Можно посмотреть в истории Actions: на первом прогоне Trivy реально поймал 9 OS-уязвимостей в базовом образе Debian и 3 CVE в `starlette` и заблокировал билд. После обновления пакетов и `fastapi`/`starlette` пайплайн стал зелёным — 0 CRITICAL/HIGH.»

### Возможные вопросы преподавателя
- **Чем Source SCA отличается от Binary SCA?**  
  Source SCA проверяет исходники и файлы зависимостей (`requirements.txt`) до сборки, а Binary SCA (Container Scanning) — уже собранный артефакт (Docker-образ целиком, включая ОС и системные библиотеки) на стадии post-build.
- **Что такое `ignore-unfixed: true` в Trivy?**  
  Игнорировать уязвимости, для которых вендор ещё не выпустил патч, чтобы пайплайн не блокировался на том, что невозможно исправить.
- **Зачем non-root пользователь в Dockerfile?**  
  Принцип минимальных привилегий: если злоумышленник получит доступ внутрь контейнера, у него не будет прав `root`.

---

## 4. ДЗ 5 — IaC: Terraform (libvirt) + Ansible (Nginx) (25 баллов)

### Подготовка и команды для лайв-демонстрации
```bash
# Запустить и зайти в Linux VM с libvirt/QEMU, Terraform и Ansible
limactl start iac-host
limactl shell iac-host

# Внутри iac-host:
# 1. Убедиться, что libvirt VM запущена (если Stopped — запустить)
virsh list --all
# если shut off: virsh start iac-web-vm

# 2. Показать манифесты Terraform и output с IP созданной VM
cd ~/iac/terraform
terraform output

# 3. Показать сгенерированный inventory и идемпотентный прогон Ansible
cd ~/iac/ansible
cat inventory.ini
ansible-playbook nginx.yaml

# 4. Показать, что Nginx внутри созданной VM отдаёт нашу HTML-страницу
curl --noproxy '*' -i http://$(terraform -chdir=../terraform output -raw vm_ip)
```

### Что рассказать (1–2 минуты)
> «Я поднял локальный Linux-хост (через Lima) и реализовал полный цикл IaC:
> 1. **Terraform (`iac/terraform/`):** разделён на `versions.tf`, `variables.tf`, `main.tf`, `outputs.tf` (зеркало провайдеров в `~/.terraformrc`). Провайдер `dmacvicar/libvirt` создаёт том диска поверх облачного образа Ubuntu 24.04, генерирует `cloud-init` ISO (создаёт пользователя `ubuntu` и прокидывает мой SSH-ключ), запускает VM `iac-web-vm` в `libvirt`, ждёт выдачи IP по DHCP и автоматически генерирует `iac/ansible/inventory.ini` через ресурс `local_file`.
> 2. **Ansible (`iac/ansible/nginx.yaml`):** подключается по SSH к созданной VM, ставит `nginx`, деплоит HTML-страницу и конфиг сайта из Jinja2-шаблонов (`templates/index.html`, `templates/site.conf`), через handler валидирует конфиг (`nginx -t`) и делает reload, после чего проверяет ответ `HTTP 200`. При повторном запуске `ansible-playbook` все таски возвращают `ok` (`changed=0`) — это демонстрирует идемпотентность.»

### Возможные вопросы преподавателя
- **Зачем разделять Terraform и Ansible?**  
  Terraform — инструмент **provisioning** (создаёт саму инфраструктуру: ВМ, сети, диски) и хранит состояние в `terraform.tfstate`. Ansible — инструмент **configuration management** (настраивает ОС и софт внутри уже созданных серверов), работает без агентов по SSH.
- **Почему `.tfstate` и `.terraform/` нужно добавлять в `.gitignore`?**  
  В `terraform.tfstate` могут храниться чувствительные данные/секреты и локальное состояние окружения, а `.terraform/` — скачанные бинарники провайдеров.
- **Что такое идемпотентность в Ansible?**  
  Многократный запуск одного и того же плейбука приводит систему к одному и тому же целевому состоянию и при повторном запуске не вносит лишних изменений (`changed=0`).
- **Как работает цикл Terraform?**  
  `terraform init` → `fmt` → `validate` → `plan` (показывает diff) → `apply` (применяет изменения) → `destroy` (удаляет ресурсы).

*(После показа остановить: `exit` и `limactl stop iac-host`.)*
