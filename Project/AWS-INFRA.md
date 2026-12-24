# Звіт про розгортання та тестування в AWS

Регіон `us-west-2`. Стан основної конфігурації Terraform зберігається у S3 з версіонуванням і шифруванням. Таблиця DynamoDB забезпечує блокування стану.

## Мережа й доступ

Створено VPC з трьома приватними й трьома публічними підмережами у трьох зонах доступності. Для вихідного трафіку приватних підмереж використано один NAT Gateway. API EKS доступний у VPC та з однієї зовнішньої IPv4-адреси з маскою /32. Група безпеки PostgreSQL дозволяє з’єднання з групи безпеки EKS на порту 5432.

## Amazon EKS та ECR

Terraform створив кластер, групу з двох вузлів, VPC CNI, CoreDNS, kube-proxy та AWS EBS CSI Driver. Сервісний обліковий запис Jenkins Builder отримує доступ до ECR через IRSA. У репозиторії модуль EKS створює вбудовану політику для входу в ECR. Під час запуску тимчасові права IAM дозволяли лише приєднання визначеної політики. Тому в окремій копії для розгортання до ролі builder приєднали керовану політику з виходу CloudFormation `BuilderLoginArn` через `aws_iam_role_policy_attachment`. Обидва варіанти надають дію `ecr:GetAuthorizationToken`.

Результати запитів kubectl до кластера після розгортання

```text
STATUS   READY   VERSION
Ready    True    v1.36.8-eks-8332631
Ready    True    v1.36.8-eks-8332631
NAME                 READY   UP-TO-DATE   AVAILABLE   AGE
coredns              2/2     2            2           2m7s
ebs-csi-controller   2/2     2            2           2m2s
```

## Amazon RDS та підсумок

Створено приватний екземпляр PostgreSQL 18.3 класу `db.t4g.micro` із шифруванням сховища. AWS відхилив початковий строк зберігання резервних копій у сім днів через обмеження Free Plan. У локальному файлі `rds-free-plan.auto.tfvars` задано `backup_retention_period = 1`. Початкове застосування створило 44 ресурси. Повторний план додав лише екземпляр БД, без зміни чи видалення інших ресурсів.

Разом створено 45 ресурсів основної конфігурації Terraform. Ресурси bootstrap та Helm-релізи платформи обліковуються окремо.

## Платформа CI/CD та моніторинг

Terraform установив чотири Helm-релізи для класу сховища Jenkins, Jenkins, Argo CD та kube-prometheus-stack із Grafana. Нижче наведено стан подів після встановлення.

```text
argocd-application-controller-0 1/1 Running
argocd-applicationset-controller-dd4659b49-5h8kx 1/1 Running
argocd-redis-755fc7dc8-fptlm 1/1 Running
argocd-repo-server-6d549c9796-gh4r4 1/1 Running
argocd-server-755b8f74c6-d4bg6 1/1 Running
jenkins-0 2/2 Running
alertmanager-monitoring-kube-prometheus-alertmanager-0 2/2 Running
grafana-6b8cd6cbfc-jzz2d 3/3 Running
monitoring-kube-prometheus-operator-79fc649986-m8lmx 1/1 Running
monitoring-kube-state-metrics-68f6687ff8-8qd8l 1/1 Running
monitoring-prometheus-node-exporter-hklnf 1/1 Running
monitoring-prometheus-node-exporter-l6bx9 1/1 Running
prometheus-monitoring-kube-prometheus-prometheus-0 2/2 Running
```

## Підключення застосунку до PostgreSQL

Через тимчасовий клієнт у приватній мережі виконано Django/init-rds.sql з перевіркою сертифіката RDS у режимі verify-full. Вхід під окремою роллю застосунку підтверджено запитом `SELECT current_user,current_database()`. Результат — `django_app|django`. Реквізити передаються застосунку з Kubernetes Secret django-db у просторі імен django. Тимчасовий клієнт видалено.

Metrics Server встановлено для отримання HPA метрик CPU.

## Розгортання Django через Jenkins та Argo CD

Збірка Jenkins `final-django #1` завершилася зі статусом `SUCCESS`. Перевірка Django не виявила помилок, усі чотири тести пройшли. Kaniko опублікував образ із тегом `f428de87ecb2-1` в ECR. Jenkins оновив Helm-чарт у [коміті f8e701f](https://github.com/Vademandr/neoversity-gitops/commit/f8e701f) у гілці main.

Argo CD синхронізував застосунок у просторі імен django. Міграції виконуються через PreSync. Статус після розгортання — `Synced Healthy Succeeded`. Обидві репліки готові. Відповіді сервісу через локальний тунель

```text
GET /       {"service": "django", "version": "f428de87ecb2-1"}
GET /ready/ {"count": 0}
```

Запит до /ready/ читає лічильник з PostgreSQL. HPA налаштовано на 2–4 репліки з цільовим використанням CPU 70 %.

## Навантажувальний тест Django в EKS

24 грудня 2026 року, регіон `us-west-2`. Завдання Kubernetes з [tests/hpa-load.py](tests/hpa-load.py) запускало чотири потоки GET-запитів до `http://django/` протягом 90 секунд. Цей маршрут показує версію застосунку й не звертається до PostgreSQL.

Успішних запитів — 89 249, помилок — 0. Середня швидкість за час тесту — близько 992 запитів/с. HPA збільшив кількість готових реплік з 2 до 4, після зняття навантаження автоматично повернувся до 2. Цільове використання CPU становить 70% від запиту 100m на репліку. Максимальне зафіксоване значення — 264% від цього запиту. Вікно стабілізації для зменшення кількості реплік — 60 с.

| Час UTC | CPU від запиту | Бажані репліки | Готові репліки |
|---|---:|---:|---:|
| 00:05:30 | 1% | 2 | 2 |
| 00:05:47 | 1% | 2 | 2 |
| 00:05:59 | 1% | 2 | 2 |
| 00:06:11 | 1% | 4 | 2 |
| 00:06:22 | 176% | 4 | 4 |
| 00:06:33 | 264% | 4 | 4 |
| 00:06:45 | 235% | 4 | 4 |
| 00:06:56 | 235% | 4 | 4 |
| 00:07:07 | 148% | 4 | 4 |
| 00:07:19 | 150% | 4 | 4 |
| 00:07:23 | 150% | 4 | 4 |
| 00:07:32 | 143% | 4 | 4 |
| 00:07:41 | 143% | 4 | 4 |
| 00:07:50 | 12% | 4 | 4 |
| 00:07:59 | 1% | 4 | 4 |
| 00:08:08 | 1% | 4 | 4 |
| 00:08:17 | 1% | 4 | 4 |
| 00:08:26 | 1% | 2 | 2 |

### Grafana та Prometheus

Усі шість панелей дашборда Neoversity Django повернули дані через API Grafana. Prometheus фіксував доступні цілі, запити за секунду, розподіл за кодами HTTP, затримку p95, CPU та пам’ять контейнерів. Метрики швидкості та p95 обчислено за рухомим вікном 2 хвилини. Це окремі виміри від лічильника клієнта за 90 секунд.

| Час UTC | Доступні цілі | Запити/с | Оцінка p95, мс |
|---|---:|---:|---:|
| 00:06:03 | 2 | 118.5 | 4.75 |
| 00:06:16 | 2 | 242.3 | 4.75 |
| 00:06:29 | 4 | 364.7 | 4.75 |
