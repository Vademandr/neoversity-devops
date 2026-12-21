# Запуск та видалення інфраструктури

Інструкція для майбутньої перевірки в AWS. Під час локального аудиту ці хмарні команди не виконувалися. Запускайте кроки окремо з каталогу `Project`, перевіряючи кожен план. Не продовжуйте після помилки. Ресурси платні.

## 1. Перед запуском

- Перевірте профіль AWS, регіон `us-west-2`, ліміти тарифного плану, доступність EKS 1.36 та двох вузлів m7i-flex.large. Виберіть PostgreSQL Single-AZ. Для обмеженого навчального тарифу перевірте можливість зберігання резервних копій 7 днів. У попередній роботі перевірено 1 день, за потреби задайте `TF_VAR_backup_retention_period=1`.
- Перевірте права створення та видалення для S3, DynamoDB, VPC, NAT, EIP, EKS, EC2, ECR, RDS, Secrets Manager та IAM. Окремо перевірте PassRole, PutRolePolicy, DeleteRolePolicy, створення OIDC та керування прив’язками політик. Політики попередніх уроків можуть не охоплювати нові імена ресурсів.
- До першої збірки потрібні опублікована гілка `final-project`, читання обох репозиторіїв та дозвіл Jenkins на запис до GitOps main. Спочатку звірте цільовий каталог. Під час повторного запуску в ньому може лишитись посилання на старий образ ECR.
- Визначте спосіб доступу до приватного API EKS. Для роботи з WSL через інтернет вкажіть лише власну поточну зовнішню IPv4-адресу з маскою /32. Порожній список вимагає мережевого доступу до VPC.

## 2. Сховище стану та ресурси

Для нового проєкту згенеруйте ім’я бакета одноразово. Збережіть ім’я та локальний стан bootstrap поза Git. Для повторного запуску з наявним станом використайте старе ім’я.

```bash
export AWS_REGION=us-west-2
aws sts get-caller-identity
export TF_VAR_state_bucket_name="neoversity-final-project-$(openssl rand -hex 8)"
terraform -chdir=bootstrap init
terraform -chdir=bootstrap plan
terraform -chdir=bootstrap apply
bucket=$(terraform -chdir=bootstrap output -raw bucket_name)
test "$bucket" = "$TF_VAR_state_bucket_name"
```

Введіть ARN постійної ролі чи користувача IAM для адміністрування кластера. ARN тимчасової сесії STS не підходить. У разі приватного підключення пропустіть обидва рядки з `my_ip`.

```bash
read -rp 'IAM ARN > ' TF_VAR_cluster_admin_arn
export TF_VAR_cluster_admin_arn
read -rp 'Public IPv4 > ' my_ip
export TF_VAR_public_api_cidrs="[\"$my_ip/32\"]"
terraform init -reconfigure -backend-config="bucket=$bucket"
terraform plan
terraform apply
```

## 3. Доступ до EKS та запуск платформи

```bash
mkdir -p .local
export KUBECONFIG="$PWD/.local/kubeconfig"
cluster=$(terraform output -raw cluster_name)
aws eks update-kubeconfig --region us-west-2 --name "$cluster" --alias "$cluster" --kubeconfig "$KUBECONFIG"
kubectl config current-context
kubectl get nodes
kubectl get deployment -n kube-system
export TF_VAR_builder_role=$(terraform output -raw builder_role)
export TF_VAR_repository_url=$(terraform output -raw repository_url)
terraform -chdir=platform init -reconfigure -backend-config="bucket=$bucket"
terraform -chdir=platform plan
terraform -chdir=platform apply
```

До встановлення перевірте, що вузли Ready, EBS CSI працює, окремого Metrics Server немає, а поточний контекст має ім’я `neoversity-final-project`. Перший запуск Argo CD може показати помилку джерела, доки Jenkins не створить каталог чарта. Перед першою збіркою підготуйте БД.

## 4. PostgreSQL та застосунок

Виконайте [init-rds.sql](Django/init-rds.sql) один раз через довірений клієнт psql із доступом через Security Group EKS. Локальний WSL без тунелю не досягне приватної БД. Адреса доступна через `terraform output -raw endpoint`, ARN керованого секрету через `terraform output -raw master_secret_arn`. Отримайте пароль dbadmin із Secrets Manager. У команді нижче `DB_HOST` позначає адресу RDS, `RDS_CA` — шлях до довіреного пакета сертифікатів RDS у клієнті.

```bash
psql -X -W "host=$DB_HOST dbname=django user=dbadmin sslmode=verify-full sslrootcert=$RDS_CA" -f Django/init-rds.sql
```

На запит клієнта задайте для django_app окремий випадковий пароль. У терміналі з налаштованим kubeconfig створіть Secret з цим паролем. За наявності Secret зупиніться та перевірте, кому він належить. Не вмикайте трасування shell.

```bash
kubectl create namespace django --dry-run=client -o yaml | kubectl apply -f -
DB_HOST=$(terraform output -raw endpoint)
read -rsp 'django_app password > ' db_password
printf 'DB_HOST=%s\nDB_PASSWORD=%s\n' "$DB_HOST" "$db_password" |
  kubectl -n django create secret generic django-db --from-env-file=/dev/stdin
unset db_password
```

Налаштуйте завдання Jenkins і `gitops-write` за [README](../README.md). Після дозволу на публікацію запустіть збірку. Перевірте всі простори імен, потім порт кожного сервісу в окремому терміналі з тим самим kubeconfig.

```bash
for ns in jenkins argocd monitoring django; do kubectl get all -n "$ns"; done
kubectl port-forward svc/jenkins 8080:8080 -n jenkins
kubectl port-forward svc/argocd-server 8081:443 -n argocd
kubectl port-forward svc/grafana 3000:80 -n monitoring
kubectl port-forward svc/django 8000:80 -n django
```

Збережіть підтвердження SUCCESS, тег образу, Synced/Healthy, відповідь Django, метрики та зміну реплік. Не включайте паролі, токени чи вміст Secret до звіту.

## 5. Видалення у зворотному порядку

1. Вимкніть збірки, дочекайтеся завершення Job, зупиніть навантаження та port-forward. Перевірте ідентичність AWS, регіон, бакет і контекст. Відновіть змінні з попередніх кроків, якщо сесію змінено. Збережіть потрібні дані Jenkins і PostgreSQL. За замовчуванням кінцевий snapshot не створюється.
2. Перевірте `terraform -chdir=platform plan -destroy`. Видаліть застосунок, поки працює контролер Argo CD. Перевірте завершення фіналізатора й відсутність Application. Після цього видаліть решту платформи.

```bash
terraform -chdir=platform destroy -target=module.argo_cd.helm_release.apps
kubectl get applications -n argocd
terraform -chdir=platform plan -destroy
terraform -chdir=platform destroy
terraform -chdir=platform state list
kubectl get pv
```

3. Перевірте видалення тому Jenkins до зупинки EBS CSI. Переконайтеся, що стан платформи порожній. Збережіть потрібні образи та після підтвердження очистьте лише ECR `neoversity-final-project-ecr`. Захист `force_delete=false` блокує видалення непорожнього репозиторію. Якщо активовано захист RDS, для видалення потрібна окрема узгоджена зміна конфігурації.
4. Виконайте `terraform plan -destroy`, потім `terraform destroy` у каталозі Project. Перевірте `terraform state list` та фактичну відсутність EKS, EC2, NAT, EIP, EBS, RDS, непотрібних знімків, ENI, IAM і секретів проєкту. Якщо видалення часткове, усуньте причину та повторіть план зі збереженим станом.
5. Лише після обох порожніх станів збережіть їхні потрібні копії у захищеному місці. Перевірте ім’я через `terraform -chdir=bootstrap output -raw bucket_name`. Після підтвердження очистьте всі версії об’єктів та маркери видалення лише у виділеному бакеті. Виконайте `terraform -chdir=bootstrap plan -destroy`, `terraform -chdir=bootstrap destroy` і перевірте `terraform -chdir=bootstrap state list`. Відкличте тимчасові права та токени, перевірте Billing після оновлення даних. Наступний повний запуск починається з bootstrap.
