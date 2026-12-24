# Фінальний проєкт DevOps · Django в Amazon EKS

**Вадим Андрющенко** · Neoversity · [Гілка final-project](https://github.com/Vademandr/neoversity-devops/tree/final-project)

Застосунок Django зберігає лічильник у PostgreSQL на Amazon RDS. Jenkins тестує код, збирає образ і публікує його в Amazon ECR. Argo CD розгортає версію з GitOps-репозиторію в Kubernetes. Інфраструктуру та платформу описано в [Terraform](Project/).

**[Звіт про запуск в AWS](Project/AWS-INFRA.md)** · [Чарт, опублікований Jenkins](https://github.com/Vademandr/neoversity-gitops/tree/f8e701f/final-project/charts/django-app) · [Запуск і видалення](Project/RUNBOOK.md) · [Локальні тести](Project/EVIDENCE.md) · [Попередня оцінка витрат](Project/AUDIT.md)

## Результати розгортання

| Компонент | Підтверджений результат |
|---|---|
| Інфраструктура | 45 ресурсів основної конфігурації в `us-west-2`, два вузли EKS 1.36 у стані Ready |
| Захист | Приватна RDS із шифруванням, доступ до PostgreSQL через Security Group, ролі IAM для сервісних облікових записів через IRSA |
| CI/CD | Jenkins `final-django #1` пройшов 4 тести й опублікував образ `f428de87ecb2-1`. Argo CD підтвердив `Synced` і `Healthy` |
| База даних | Запит `GET /ready/` успішно прочитав лічильник з PostgreSQL 18.3 під роллю `django_app` |
| Моніторинг | Усі 6 панелей Grafana отримали дані з Prometheus |
| Автомасштабування | За 90 секунд виконано **89 249 запитів без помилок**. Кількість готових реплік змінилася **2 → 4 → 2** |

Навантаження подавали на `GET /`, що повертає версію без запиту до БД. Зв’язок із PostgreSQL перевіряли окремо. Сервіси доступні через `kubectl port-forward` у межах активного кластера.

## Архітектура

```mermaid
flowchart LR
  Source[GitHub final-project] --> Jenkins
  Jenkins -->|Kaniko| ECR
  Jenkins -->|Чарт і тег| GitOps[GitHub GitOps]
  GitOps --> Argo[Argo CD]
  subgraph EKS[Amazon EKS]
    Jenkins
    Argo -->|Helm| Django
    Metrics[Metrics Server] --> HPA
    HPA -->|2–4 репліки| Django
    Django -->|/metrics| Prometheus --> Grafana
  end
  ECR -->|Образ| Django
  Django -->|TLS 5432| RDS[(RDS PostgreSQL)]
```

## Структура

| Каталог | Призначення |
|---|---|
| [bootstrap](Project/bootstrap/) | Окремий Terraform із локальним станом для створення S3 та таблиці блокувань DynamoDB |
| [Project](Project/main.tf) | VPC у трьох зонах доступності, один NAT Gateway, EKS з EBS CSI, ECR та приватна RDS PostgreSQL |
| [platform](Project/platform/) | Окремі Helm-релізи Jenkins, Argo CD, Metrics Server та kube-prometheus-stack після підготовки кластера |
| [Django](Project/Django/) | Застосунок, Dockerfile, Docker Compose та Jenkinsfile |
| [charts/django-app](Project/charts/django-app/) | Helm-шаблони Deployment, Service, ConfigMap та HPA |
| [tests](Project/tests/) | Перевірки Terraform, рендерингу Helm і сценарію оновлення GitOps |

## Локальна перевірка

Потрібні Terraform 1.17.3, Helm, Python 3 з PyYAML, OpenSSL, curl та Docker Compose. Виконайте з кореня репозиторію. Під час першої ініціалізації Terraform може завантажити провайдери з реєстру. Параметр `-backend=false` залишає S3 відключеним.

```bash
cd Project
for dir in bootstrap . platform; do
  terraform -chdir="$dir" init -backend=false -input=false -lockfile=readonly
done
bash tests/check.sh
```

Тести Terraform використовують `mock_provider "aws"` і лише будують тестові плани. Сценарій GitOps використовує тимчасовий локальний індекс Git та імітує коміт і відправлення змін. Docker Compose перевіряє конфігурацію без запуску контейнерів.

## Параметри повторного розгортання

- Регіон AWS — `us-west-2`. Префікс ресурсів — `neoversity-final-project`.
- Для bootstrap задайте `state_bucket_name` з префіксом `neoversity-final-project-` і унікальним суфіксом із 12–32 малих латинських літер або цифр. Збережіть локальний стан bootstrap окремо від Git.
- Для обох S3 backend потрібно буде передати назву створеного бакета через `-backend-config="bucket=..."`. Ключі стану розділено між `final-project/infrastructure/terraform.tfstate` і `final-project/platform/terraform.tfstate`. Спільна таблиця блокувань — `final-project-locks`.
- Обов’язкова змінна `cluster_admin_arn` приймає ARN користувача або ролі IAM. За замовчуванням API EKS приватний. Для доступу ззовні VPC змінна `public_api_cidrs` приймає лише окремі IPv4-адреси з маскою /32.
- Для платформи потрібні виходи `builder_role` і `repository_url` з основної конфігурації та файл `Project/.local/kubeconfig` з контекстом `neoversity-final-project`.
- Шлях сценарію в Jenkins — `Project/Django/Jenkinsfile`. У зовнішньому GitOps-репозиторії для фінального проєкту виділено шлях `final-project/charts/django-app`.

## Django та PostgreSQL

Для автоматичної перевірки з кореня репозиторію виконайте команду нижче. Скрипт створює тимчасовий проєкт Compose з випадковими паролями та вільним портом. Після тесту він прибирає власні контейнери, мережу та том.

```bash
bash Project/tests/integration.sh
```

Для ручної перевірки створіть локальний файл з випадковими паролями лише перед першим запуском. Збережіть його для наступних запусків із тим самим томом. Файл виключено з Git.

```bash
cd Project/Django
if [ ! -e .env ]; then
  (umask 077
   printf 'POSTGRES_PASSWORD=%s\nDB_PASSWORD=%s\n' "$(openssl rand -hex 24)" "$(openssl rand -hex 24)" > .env)
fi
docker compose up -d --build
curl --retry 15 --retry-all-errors --retry-delay 1 -fsS http://127.0.0.1:8000/counter/
curl -fsS -X POST http://127.0.0.1:8000/counter/
curl -fsS http://127.0.0.1:8000/counter/
docker compose down
```

GET читає лічильник, POST збільшує його в транзакції. Дані зберігаються в томі `pgdata`. Якщо база недоступна, `/counter/` повертає HTTP 503. Kubernetes перевіряє підключення до БД через GET на `/ready/`. Кореневий маршрут повертає версію застосунку. Демонстраційний POST не має автентифікації, тому сервіс призначено для локальної перевірки та port-forward.

## Підготовка до EKS і RDS

Terraform створює базу `django` для PostgreSQL. Модуль також підтримує MySQL, але застосунок налаштовано на PostgreSQL. Правило Security Group дозволяє TCP 5432 від групи безпеки керованих вузлів EKS. Воно діє на рівні вузлів, тому доступ до БД додатково контролюють облікові дані. Ролі IAM для застосунку з доступом до секрету адміністратора не потрібно.

Перед першою синхронізацією застосунку в AWS потрібно виконати такі дії.

1. З довіреного середовища з доступом до приватної БД підключитися через psql як адміністратор до бази `django`. Для RDS використати [init-rds.sql](Project/Django/init-rds.sql), який запитує пароль ролі через `\password`. Для локальних одноразових баз використовується [init.sql](Project/Django/init.sql). Не передавайте відкритий пароль у SQL до RDS, де ввімкнено журналювання DDL.
2. У просторі імен `django` підготувати Kubernetes Secret `django-db` з ключами `DB_HOST` (endpoint без порту) та `DB_PASSWORD` (пароль ролі застосунку). Не зберігати значення у Git, Helm values чи Terraform. Для RDS задано `sslmode=require`, локально TLS вимкнено.
3. Запустити першу збірку Jenkins після налаштування доступу до GitOps. Argo CD виконує міграції через окремий PreSync Job до оновлення реплік Django.

Після локальних перевірок потрібно підтвердити взаємодію EKS і RDS, повний цикл CI/CD, моніторинг та автомасштабування в AWS.

## CI/CD фінального проєкту

[Jenkinsfile](Project/Django/Jenkinsfile) описує чотири етапи.

1. Jenkins отримує гілку `final-project` з `Vademandr/neoversity-devops`. Тег образу складається з перших 12 символів SHA коміту та номера збірки.
2. Перед публікацією Jenkins перевіряє адресу ECR, URL GitOps і тег. Контейнер Python виконує `manage.py check` і тести Django без підключення до БД.
3. Kaniko збирає образ з каталогу `Project/Django` і публікує його в ECR. Terraform прив’язує роль IAM до ServiceAccount `jenkins:builder` через IRSA.
4. [Скрипт публікації](Project/ci/publish.sh) копіює чарт з `Project/charts/django-app` у `final-project/charts/django-app` гілки `main` репозиторію `Vademandr/neoversity-gitops`. У копії оновлюються адреса та тег образу. Повторна публікація ідентичного вмісту пропускається. Файли, відсутні в джерелі, автоматично не видаляються.

Argo CD стежить за цим каталогом і синхронізує застосунок у просторі імен `django`. До першої публікації каталог може бути відсутнім і Argo CD повідомлятиме про помилку джерела. Після публікації PreSync Job застосовує міграції до оновлення Deployment. Автоматична синхронізація використовує `prune` і `selfHeal`.

### Локальна перевірка без AWS

З кореня репозиторію виконайте команди нижче. Для першого кроку потрібні ініціалізовані провайдери Terraform. Для другого потрібні локальні архіви `jenkins-5.15.19.tgz` та `argo-cd-10.20.12.tgz` у кеші Helm. Інший каталог можна передати першим аргументом скрипту.

```bash
bash Project/tests/check.sh
bash Project/tests/helm-platform.sh
docker build -t neoversity-final-django:ci Project/Django
docker run --rm --network none -v "$PWD/Project:/workspace/Project:ro" \
  -w /workspace neoversity-final-django:ci sh Project/ci/test.sh
```

### Перший запуск у кластері

Ці кроки знадобляться після публікації гілки, підготовки БД та розгортання платформи. Перед запуском перевірте цільовий обліковий запис і контекст Kubernetes. Збірка публікує образ в ECR та зміни в GitHub.

- Використайте [конфігурацію завдання Jenkins](Project/ci/jenkins-job.xml) для імпорту через Jenkins CLI командою `create-job final-django < Project/ci/jenkins-job.xml`. Або створіть Pipeline з Git SCM вручну, вказавши гілку `*/final-project` та Script Path `Project/Django/Jenkinsfile`.
- Конфігурація передбачає читання обох репозиторіїв без автентифікації. Для запису додайте в Jenkins облікові дані типу Username with password з ID `gitops-write`. Токен повинен мати право запису вмісту лише в цільовий GitOps-репозиторій. Не додавайте його до Git або Terraform.
- Запустіть Build Now один раз для реєстрації опитування SCM кожні п’ять хвилин. Перевірте результат SUCCESS, тег в ECR, ревізію GitOps, стани Synced та Healthy і відповідність поля `version` на маршруті `/` тегу збірки.

## Моніторинг

[Модуль monitoring](Project/modules/monitoring/) підключено до конфігурації `platform`. Helm-реліз `monitoring` встановлює kube-prometheus-stack 96.9.1 у просторі імен `monitoring`. До складу входять Prometheus Operator, Prometheus, Grafana, Alertmanager, Node Exporter і kube-state-metrics. Моніторинг недоступних внутрішніх компонентів керованої панелі EKS вимкнено. Для навчального запуску Prometheus зберігає історію до 6 годин із лімітом 1 ГБ. Постійний том для метрик не налаштовано, після заміни Pod історія може зникнути.

ServiceMonitor знаходить у просторі імен `django` Service з міткою `app=django` та іменованим портом `http`. Кожні 15 секунд Prometheus читає `/metrics` з кожної репліки. Перевірки `/ready/` та запити до `/metrics` не входять у статистику користувацьких запитів. Поточна конфігурація передбачає один процес Gunicorn на Pod.

Grafana завантажує стандартні дашборди Kubernetes і [Neoversity Django](Project/modules/monitoring/django.json). На ньому видно кількість доступних цілей, запити за секунду, відповіді за кодом HTTP, 95-й перцентиль часу відповіді, CPU та оперативну пам’ять окремих Pod. Для графіків швидкості та затримки потрібні запити до `/` або `/counter/` і щонайменше два вимірювання.

### Локальна перевірка

З каталогу `Project` завантажте архів чарта один раз, якщо його ще немає в локальному кеші.

```bash
mkdir -p .local/charts
helm pull kube-prometheus-stack --version 96.9.1 --destination .local/charts \
  --repo https://prometheus-community.github.io/helm-charts
python3 tests/helm-monitoring.py
bash tests/monitoring.sh
```

Перша перевірка генерує маніфести без доступу до кластера. Друга запускає тимчасовий проєкт Docker Compose із PostgreSQL, Django, Prometheus і Grafana. Локальний Prometheus опитує Django кожні 3 секунди. Тест звертається до API Grafana, перевіряє запити PromQL та наявність даних на перших чотирьох панелях. Дані контейнерів для двох інших панелей надходять від kubelet у Kubernetes. Після завершення тест прибирає свої контейнери, мережу та том.

### Перевірка після розгортання в EKS

```bash
kubectl get all -n monitoring
kubectl get servicemonitor django -n monitoring
kubectl port-forward svc/grafana 3000:80 -n monitoring
```

Відкрийте [Grafana](http://localhost:3000), увійдіть як `admin` з паролем із ключа `admin-password` Secret `grafana` у просторі імен `monitoring`. У Dashboards відкрийте Neoversity Django та стандартні дашборди Kubernetes. Під час навантаження порівняйте число цілей із готовими Pod, перевірте CPU, пам’ять та коди відповідей. Збережіть знімки без облікових даних.

## Автомасштабування Django

[Metrics Server](Project/modules/metrics-server/) встановлюється через Helm у `kube-system` разом з іншими компонентами платформи. Він опитує kubelet кожні 15 секунд і надає Kubernetes API `metrics.k8s.io`. HPA використовує ці показники CPU. Prometheus збирає історію метрик для Grafana окремо. Перед розгортанням перевірте, чи в кластері вже є Metrics Server, щоб уникнути конфлікту двох інсталяцій.

[HPA](Project/charts/django-app/templates/hpa.yaml) керує кількістю Pod Django. Значення за замовчуванням наведено у [values.yaml](Project/charts/django-app/values.yaml).

| Параметр | Значення |
|---|---|
| Мінімум і максимум | 2–4 репліки |
| Запит і ліміт CPU на контейнер | 100m і 500m |
| Запит і ліміт пам’яті | 96Mi і 256Mi |
| Цільове середнє споживання CPU | 70% від запиту, тобто 70m на Pod |
| Вікно стабілізації збільшення / зменшення | 0 / 60 секунд |

За активного HPA Helm пропускає поле `spec.replicas` у Deployment. Після вимкнення `autoscaling.enabled` чарт фіксує кількість Pod на значенні `replicas`. Кількість вузлів EKS цей механізм не змінює.

### Відтворення в локальному Kubernetes

Виконайте з каталогу `Project`. Потрібні Docker, k3d, kubectl, Helm, OpenSSL, Python 3 і PyYAML. Для кластера використовується окремий kubeconfig. Приклад розраховано на новий одноразовий кластер з вільним локальним портом 16547.

```bash
mkdir -p .local/charts
helm pull metrics-server --version 3.14.0 --destination .local/charts \
  --repo https://kubernetes-sigs.github.io/metrics-server/
python3 tests/helm-metrics.py
docker build -t neoversity-final-django:local Django
docker pull postgres:16-alpine
docker pull registry.k8s.io/metrics-server/metrics-server:v0.9.0
export KUBECONFIG="$PWD/.local/hpa-$(openssl rand -hex 6).config"
cluster="neo-hpa-$(openssl rand -hex 4)"
k3d cluster create "$cluster" --image rancher/k3s:v1.35.1-k3s1 \
  --no-lb --api-port 127.0.0.1:16547 --timeout 180s \
  --kubeconfig-update-default=false --kubeconfig-switch-context=false \
  --k3s-arg '--disable=traefik,servicelb,metrics-server,local-storage@server:*'
(umask 077; k3d kubeconfig get "$cluster" > "$KUBECONFIG")
k3d image import -c "$cluster" neoversity-final-django:local postgres:16-alpine \
  registry.k8s.io/metrics-server/metrics-server:v0.9.0
helm install metrics-server .local/charts/metrics-server-3.14.0.tgz \
  -n kube-system -f modules/metrics-server/values.yaml
bash tests/hpa-local.sh
python3 tests/hpa-load.py --context "k3d-$cluster"
```

[Сценарій підготовки](Project/tests/hpa-local.sh) створює тимчасову PostgreSQL з випадковими паролями та виконує міграції. Лише в локальних маніфестах він вимикає SSL для тестової БД. [Сценарій навантаження](Project/tests/hpa-load.py) очікує метрики й мінімальну кількість готових реплік. Потім створює обмежений у часі Job з чотирма потоками GET-запитів до кореневого маршруту сервісу Django на 90 секунд. Job не змінює лічильник у БД. Після навантаження тест перевіряє повернення до початкової кількості Pod. Час реакції залежить від готовності Pod, періоду вимірювання й вікна стабілізації.

Після перевірки у тому самому терміналі перегляньте події та приберіть лише створений тестовий кластер.

```bash
kubectl --context "k3d-$cluster" -n django describe hpa django
k3d cluster delete "$cluster"
unset KUBECONFIG
```

### Перевірка HPA після розгортання в EKS

Дочекайтеся синхронізації Django через Argo CD та готовності двох реплік. З каталогу `Project` перевірте цільовий контекст і доступність API метрик. Запускайте навантаження лише в навчальному середовищі.

```bash
kubectl --context neoversity-final-project -n django top pods
kubectl --context neoversity-final-project -n django get hpa
python3 tests/hpa-load.py --context neoversity-final-project
kubectl --context neoversity-final-project -n django describe hpa django
```

Динаміку CPU та кількість готових реплік під час тесту наведено у [звіті AWS](Project/AWS-INFRA.md). На початку роботи `<unknown>` може означати, що перше вимірювання ще не надійшло.
