# Урок 8–9. Доставка Django в EKS

Jenkins опитує гілку `lesson-8-9` кожні п’ять хвилин. У тимчасовому Pod агент Kaniko збирає `app/Dockerfile` без Docker socket та публікує образ в ECR. Контейнер Git записує адресу ECR і тег `<12 символів SHA>-<номер збірки>` у `charts/django-app/values.yaml` окремого репозиторію. Argo CD читає його гілку `main` і синхронізує namespace `django`. Django повертає версію з ConfigMap, тому результат можна звірити з Jenkins. Застосунок не зберігає даних і не потребує БД.

## Підготовка GitHub

1. Опублікуйте цей проєкт у [neoversity-devops](https://github.com/Vademandr/neoversity-devops) у гілці `lesson-8-9`. Jenkins має отримати доступ на читання.
2. Створіть порожній публічний репозиторій `Vademandr/neoversity-gitops`. Для першого коміту в `main` скопіюйте каталог `charts/` зі збереженням шляху. Якщо поруч уже є підготовлена локальна копія `neoversity-gitops`, використайте її. Далі змінюйте чарт саме там. Початковий порожній тег відкладає створення Deployment до першої збірки.
3. Створіть fine-grained GitHub token лише для другого репозиторію з правом Contents read/write. Гілка має дозволяти прямий push. Не додавайте токен у файли. У публічному values.yaml буде видно адресу ECR з номером AWS-акаунта. Образ залишається приватним.

## Terraform

Потрібні Bash, AWS CLI v2 з налаштованим профілем, Terraform 1.17.3, kubectl, Helm, Git і Python з PyYAML. Працюйте з кореня проєкту в одній сесії. Перевірте обліковий запис та права на IAM, VPC, EKS, EC2, ECR, S3 і DynamoDB. EKS, два вузли, NAT Gateway та EBS платні.

### 1. Сховище стану

Локальний стан `bootstrap` керує версійованим S3 та блокуванням DynamoDB. Збережіть його захищену резервну копію. Для повторного запуску використовуйте те саме ім’я бакета.

```bash
umask 077
export AWS_REGION=us-west-2
aws sts get-caller-identity
mkdir -p .local
export TF_VAR_state_bucket_name=neoversity-lesson-8-9-$(aws sts get-caller-identity --query Account --output text)
terraform -chdir=bootstrap init
terraform -chdir=bootstrap apply
cat >.local/state.tfbackend <<CONFIG
bucket = "$TF_VAR_state_bucket_name"
region = "us-west-2"
encrypt = true
dynamodb_table = "lesson-8-9-locks"
CONFIG
```

### 2. Мережа, ECR та EKS

Укажіть постійний ARN користувача або ролі, під якою працює AWS CLI. Для сесії STS використовуйте ARN відповідної IAM-ролі. Введіть зовнішню IPv4-адресу свого підключення без маски. Приватні вузли виходять через NAT, публічний API доступний лише з указаного /32.

```bash
read -rp 'IAM ARN: ' TF_VAR_cluster_admin_arn
export TF_VAR_cluster_admin_arn
read -rp 'IPv4: ' ip
export TF_VAR_public_api_cidrs="[\"$ip/32\"]"
terraform init -backend-config=.local/state.tfbackend -backend-config=key=infra/terraform.tfstate
terraform plan -out=infra.tfplan
terraform apply infra.tfplan
export KUBECONFIG="$PWD/.local/kubeconfig"
aws eks update-kubeconfig --name lesson-8-9 --alias lesson-8-9 --kubeconfig "$KUBECONFIG"
kubectl get nodes
kubectl -n kube-system get pods
```

Дочекайтеся Ready на обох вузлах. IRSA прив’язує роль публікації до `jenkins:builder`. Політика ECR дає їй доступ до одного репозиторію. Для EBS CSI виділена власна роль.

### 3. Jenkins та Argo CD

Окремий стан платформи дозволяє встановити Helm-релізи після готовності API та видалити їх до знищення кластера. За іншої назви GitOps-репозиторію задайте `TF_VAR_gitops_url` як HTTPS URL із закінченням .git.

```bash
export TF_VAR_builder_role=$(terraform output -raw builder_role)
export TF_VAR_repository_url=$(terraform output -raw repository_url)
terraform -chdir=platform init -backend-config=../.local/state.tfbackend -backend-config=key=platform/terraform.tfstate
terraform -chdir=platform apply
helm list -A
kubectl -n jenkins get pvc,pods
kubectl -n argocd get applications
```

Адреси сервісів є в outputs. Початкові паролі читайте безпосередньо з Kubernetes у приватному терміналі, не публікуйте їх у звіті. В окремих терміналах повторіть `export KUBECONFIG="$PWD/.local/kubeconfig"` і запустіть по одному port-forward.

```bash
kubectl -n jenkins get secret jenkins -o jsonpath='{.data.jenkins-admin-password}' | base64 -d; echo
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
kubectl -n jenkins port-forward svc/jenkins 8080:8080
kubectl -n argocd port-forward svc/argocd-server 8443:443
```

## Перевірка Jenkins job

1. На http://localhost:8080 увійдіть як admin. Додайте Credentials → Username with password, ID `gitops-write`, логін GitHub і токен замість пароля. Використовуйте лише довірені гілки.
2. New Item → Pipeline → Pipeline script from SCM → Git. URL `https://github.com/Vademandr/neoversity-devops.git`, гілка `*/lesson-8-9`, Script Path `Jenkinsfile`. Для приватного джерела додайте окремі облікові дані читання.
3. Один раз натисніть Build Now, щоб Jenkins зареєстрував pollSCM. У Console Output перевірте Checkout, Build and publish та Update GitOps. Надалі зміни у вихідній гілці запускають збірку автоматично.
4. Звірте тег у ECR з останнім комітом GitOps. Якщо push відхилено через паралельну зміну main, запустіть нову збірку. Конвеєр не перезаписує історію примусово.

```bash
aws ecr list-images --repository-name lesson-8-9-ecr
kubectl -n argocd get application django -o wide
kubectl -n django rollout status deployment/django
kubectl -n django get deployment django -o jsonpath='{.spec.template.spec.containers[0].image}'; echo
kubectl -n django port-forward svc/django 8000:80
```

## Перевірка Argo CD

На https://localhost:8443 увійдіть як admin із початковим паролем Argo CD. У Applications → django перевірте ревізію main, стани Synced і Healthy та два готові Pod. У другому терміналі виконайте `curl -fsS http://localhost:8000/`. Поле version має збігтися з тегом образу. Для звіту збережіть знімки успішної job, тега ECR та дерева ресурсів без секретів. HPA вимкнений за замовчуванням, для нього потрібен Metrics Server.

## Локальні тести

Після ініціалізації трьох каталогів виконайте `bash tests/check.sh`. Для перевірки без AWS у свіжій копії виконайте перед тестом `for d in bootstrap . platform; do terraform -chdir="$d" init -backend=false; done`. Тест підміняє Git та перевіряє рендеринг Helm до і після запису тега. Образ можна зібрати командою `docker build -t lesson-8-9:check app`.

## Видалення ресурсів

Зупиніть job і дочекайтеся завершення збірок. Перевірте контекст і акаунт. Збережіть потрібні образи та дані Jenkins. Видалення Application має завершитися до видалення контролера Argo CD.

```bash
kubectl config current-context
aws sts get-caller-identity
terraform -chdir=platform destroy -target=module.argo_cd.helm_release.apps
terraform -chdir=platform destroy
kubectl get pv
aws ecr list-images --repository-name lesson-8-9-ecr
```

Дочекайтеся видалення тому Jenkins. Після перевірки видаліть усі образи саме з `lesson-8-9-ecr` через консоль ECR, бо для непорожнього репозиторію діє захист. Виконайте `terraform destroy` у корені. Перевірте відсутність вузлів, NAT Gateway, EBS та EIP проєкту.

Лише після успішного видалення обох стеків збережіть потрібні копії стану, перевірте ім’я через `terraform -chdir=bootstrap output -raw bucket_name` та очистьте цей бакет разом із версіями й маркерами видалення в консолі S3. Виконайте `terraform -chdir=bootstrap destroy`. Наступного разу почніть із bootstrap.
