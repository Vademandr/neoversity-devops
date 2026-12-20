# ДЗ 7. Django на Amazon EKS

**Статус — часткове розгортання.** Перший запуск зупинився через iam:PassRole, другий після виправлення цього дозволу та додавання iam:GetRole для SLR досяг створення managed node group. AWS залишав її в CREATING понад 30 хвилин, без EC2 та повідомлень про помилки health. Заради резерву часу на прибирання очікування припинено. Helm, HTTP та HPA у живому кластері не перевірені. [Фактичні результати](EVIDENCE.md).

Нижче наведено інструкції для повторного запуску. Перед повторним запуском перевірити SLR, доступність managed node groups у Free Plan та причину тривалого CREATING. Не повторювати запуск без усунення причини, окремого погодження бюджету, доступу та видалення. Після очищення потрібно повторно створити backend, інфраструктуру та образ. Не використовувати плани попереднього запуску.

## Структура та локальна перевірка

- `main.tf`, `versions.tf`, `backend.tf.example` та `modules/{s3-backend,vpc,ecr}` адаптують ДЗ5. Нова VPC 10.0.0.0/16 отримує новий ID. У us-west-2a/b/c публічні /24 мають третій октет 1–3, приватні 4–6. Теги elb/internal-elb розрізняють підмережі. Один NAT у зоні a економить кошти, але створює залежність від однієї зони та міжзонний трафік.
- `modules/eks` керує API, доступом, ролями, OIDC, managed node group, VPC CNI, CoreDNS і kube-proxy. [EKS 1.36](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html) у стандартній підтримці до 02.08.2027, збігається з kubectl 1.36 і [сумісний з Helm 4.3](https://helm.sh/docs/topics/version_skew/). Перевірити регіон і акаунт перед запуском.
- `app/` містить копію Django з ДЗ4. Замість Compose та Nginx запити йдуть через NLB до Gunicorn на 8000. Маршрут `/` виконує SELECT 1, у разі помилки повертає 503. DEBUG вимкнено.
- `charts/django-app` містить вебзастосунок, PostgreSQL 16, Job, ConfigMap, Service та HPA. Один реліз на окремий namespace через фіксовану назву db.
- `tests/` перевіряє рендеринг без Kubernetes. Потрібні Bash, Git, Python 3 з PyYAML, Terraform 1.17.3, AWS provider 6.75.0, Helm 4.3.3. Для наступних кроків також AWS CLI v2, Docker з Buildx, kubectl 1.36, curl, openssl.

```bash
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
bash tests/check.sh
```

## Хто виконує команди

Спочатку власник перевіряє Billing, квоти та [інструкції IAM](IAM.md). Лише після окремого погодження операції Terraform, ECR та AWS CLI нижче виконує ecr-user з погодженим профілем у us-west-2. Для Helm і kubectl той самий профіль ecr-user отримує токен EKS через роль lesson-7-kube-admin. Власник спочатку створює роль з [окремою політикою довіри](trust/lesson-7-kube-admin.json) за [IAM.md](IAM.md). Не прикріплювати до ролі жодних AWS permissions policies. Керування політикою контролера і видалення версій S3 залишаються у власника в окремій сесії.

## Після погодження. Bootstrap і мережа

Запускати з кореня lesson-7 в одній сесії Bash. Не вмикати трасування. Обрати погоджений профіль з тимчасовими обліковими даними. Значення для Terraform нижче беруться з перевірених локальних чернеток. Не публікувати їх та не виводити змінні. Усі імена мають бути вільними. Не імпортувати старі ресурси.

```bash
set -euo pipefail
umask 077
export AWS_REGION=us-west-2 AWS_PAGER=""
aws eks describe-cluster-versions --cluster-versions 1.36 --query 'clusterVersions[].versionStatus'
python3 -B tests/helper.py --private
TF_VAR_ecr_principal_arn=$(python3 -c 'import json; print(json.load(open(".local/iam/trust/lesson-7-kube-admin.json"))["Statement"][0]["Principal"]["AWS"])')
TF_VAR_cluster_admin_arn="${TF_VAR_ecr_principal_arn%:user/*}:role/lesson-7-kube-admin"
TF_VAR_state_bucket_name=$(python3 -c 'import re; print(re.search(r"neoversity-lesson-7-[a-z0-9]{12,32}",open(".local/iam/lesson-7-storage.json").read())[0])')
export TF_VAR_ecr_principal_arn TF_VAR_cluster_admin_arn TF_VAR_state_bucket_name
read -rp 'WSL public egress IPv4/32: ' CLIENT
export TF_VAR_public_api_cidrs
TF_VAR_public_api_cidrs=$(python3 -c 'import ipaddress,json,sys; n=ipaddress.IPv4Network(sys.argv[1]); assert n.prefixlen==32 and n.is_global; print(json.dumps([str(n)]))' "$CLIENT")
terraform init
terraform plan -target=module.s3_backend
terraform apply -target=module.s3_backend
BUCKET=$(terraform output -raw bucket_name)
test ! -e backend.tf
cp backend.tf.example backend.tf
terraform init -migrate-state -backend-config="bucket=$BUCKET"
terraform plan
terraform apply
```

Продовжувати лише за стандартної підтримки версії та після перевірки кожного плану. Target потрібен один раз для створення сховища з локальним станом. Підтвердити перенесення до S3, перевірити `terraform state list` локально без публікації. DynamoDB lock table потрібна за умовою ДЗ, [dynamodb_table застаріває](https://developer.hashicorp.com/terraform/language/backend/s3). Не видаляти копії стану, доки не звірено міграцію. Захищати локальні резервні копії.

Поза VPC звичайна WSL не має маршруту до приватного endpoint. У прикладі вище обов’язково ввести перевірену зовнішню адресу виходу WSL після VPN/NAT з /32. Приватний endpoint залишається увімкненим. За зміни адреси переглянути план і погодити новий /32. Без змінної API приватний. Потрібен маршрут і DNS до VPC. Якщо їх немає, **до повного плану** погодити та задати TF_VAR_public_api_cidrs як JSON-масив із власним зовнішнім IPv4/32. Не відкривати API всім. Параметр nodes задає instance_type (x86_64), min, desired, max. Два t3.medium дають сумарно 4 vCPU і 8 GiB до резервів. Для звичайного IPv4 CNI без prefix delegation орієнтир 3 × (6 − 1) + 2 = 17 pod на вузол. Фактичні allocatable, IP, DaemonSet та розподіл перевірити на вузлах. Шість Django потребують 1,5 CPU і 1536 MiB за requests, БД ще 250m і 512 MiB. Залишити запас на системні pod, Job і rolling update. HPA не додає вузлів.

Після створення дочекатися ACTIVE для кластера, add-on та групи вузлів. Керований CNI має власну роль до старту вузлів. Access entry створюється через API EKS, після нього прив’язується політика. Врахувати eventual consistency IAM. Звірити issuer, aud та sub за IAM.md.

## Образ і доступ

```bash
REPO=$(terraform output -raw repository_url)
CLUSTER=$(terraform output -raw cluster_name)
VPC=$(terraform output -raw vpc_id)
ROLE=$(terraform output -raw controller_role)
EIP=$(aws ec2 describe-nat-gateways --nat-gateway-ids "$(terraform output -raw nat_gateway_id)" --query 'NatGateways[0].NatGatewayAddresses[0].AllocationId' --output text)
[[ "$EIP" == eipalloc-* ]]
TAG=lab-v1
REGISTRY=${REPO%%/*}
aws ecr get-login-password | docker login --username AWS --password-stdin "$REGISTRY"
docker buildx build --platform linux/amd64 --load -t lesson-7:"$TAG" app
docker tag lesson-7:"$TAG" "$REPO:$TAG"
docker push "$REPO:$TAG"
docker logout "$REGISTRY"
mkdir -p .local
export KUBECONFIG="$PWD/.local/kubeconfig"
aws eks update-kubeconfig --name "$CLUSTER" --role-arn "$TF_VAR_cluster_admin_arn" --alias lesson-7 --kubeconfig "$KUBECONFIG"
test "$(kubectl config current-context)" = lesson-7
test "$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')" = "$(aws eks describe-cluster --name "$CLUSTER" --query cluster.endpoint --output text)"
kubectl get nodes
kubectl describe nodes
```

[AWS CLI update-kubeconfig](https://docs.aws.amazon.com/cli/latest/reference/eks/update-kubeconfig.html) виконує DescribeCluster як ecr-user. Залишити цей профіль активним для kubectl і Helm. Параметр --role-arn налаштовує отримання токена через AssumeRole під час автентифікації Kubernetes. Не використовувати --assume-role-arn для читання конфігурації та не перемикати Terraform на роль без AWS-дозволів. Потрібен STANDARD access entry саме для IAM ARN ролі, з AmazonEKSClusterAdminPolicy у межах lesson-7. Перед кожною новою сесією звіряти контекст, адресу й акаунт. Для нових збірок використовувати новий тег.

## Контролер і метрики

[Офіційний чарт](https://aws.github.io/eks-charts/index.yaml) 3.6.3 рендериться з Kubernetes 1.36.0. [Metrics Server 0.8.x](https://github.com/kubernetes-sigs/metrics-server/tree/v0.8.0) підтримує 1.31+. Це статична перевірка. Перевірити доступ від control plane до webhook TCP 9443, від Metrics Server до kubelet 10250 і вихід через NAT для образів, STS та AWS API. Залишити увімкненим керування NLB SG у контролері. Перевірити frontend ingress тільки від погодженого /32 на 80, backend від SG балансувальника до pod на 8000, включно з health checks. Не відкривати порти вузлів для всього інтернету. [Для IP targets](https://kubernetes-sigs.github.io/aws-load-balancer-controller/latest/guide/service/annotations/) явно ввімкнено збереження адреси клієнта. Перевірити політику контролера перед використанням.

Terraform створює довіру IRSA до конкретного issuer. Після перегляду [політики й інструкції AWS](https://docs.aws.amazon.com/eks/latest/userguide/lbc-helm.html) уповноважений власник окремо створює та прикріплює політику контролера. Не виконувати з неперевіреним JSON.

```bash
curl -fsSL https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v3.6.3/docs/install/iam_policy.json -o .local/lbc.json
echo '16f232c9d9f79366fe949c4550ad517a202380058a9e48d45a4e215044a20a6a  .local/lbc.json' | sha256sum -c -
```

```bash
helm repo add eks https://aws.github.io/eks-charts
helm repo update eks
helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
  -n kube-system --version 3.6.3 --wait \
  --set clusterName="$CLUSTER",region="$AWS_REGION",vpcId="$VPC" \
  --set serviceAccount.create=true,serviceAccount.name=aws-load-balancer-controller \
  --set-string "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn=$ROLE"
METRICS=https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.8.0/components.yaml
curl -fsSL "$METRICS" -o .local/metrics.yaml
kubectl apply -f .local/metrics.yaml
kubectl -n kube-system rollout status deployment/metrics-server
kubectl top nodes
```

Встановлювати [Metrics Server](https://github.com/kubernetes-sigs/metrics-server) лише за відсутності іншої інсталяції. Дочекатися появи метрик. Не вимикати перевірку TLS.

## PostgreSQL, міграція і HTTP

```bash
kubectl create namespace lesson-7
{
  printf 'POSTGRES_PASSWORD=%s\n' "$(openssl rand -hex 32)"
  printf 'DJANGO_SECRET_KEY=%s\n' "$(openssl rand -hex 48)"
} | kubectl -n lesson-7 create secret generic django-credentials --from-env-file=/dev/stdin
test -n "$CLIENT"
deploy_lab() {
  helm upgrade --install lab charts/django-app -n lesson-7 \
    --set-string image.repository="$REPO",image.tag="$TAG" \
    --set-string "sourceRanges[0]=$CLIENT" \
    --set-string "config.DJANGO_ALLOWED_HOSTS=$1" \
    --wait --wait-for-jobs --timeout 10m
}
deploy_lab localhost
HOST=$(kubectl -n lesson-7 get svc lab-web -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
test -n "$HOST"
deploy_lab "localhost\\,$HOST"
curl -fsS --max-time 10 "http://$HOST/"
```

Secret передається через stdin, не через Git, значення Helm або аргументи процесу. Не дублювати Secret при оновленні. Перший запуск дозволяє localhost для readiness. Другий додає точний DNS NLB без wildcard. Публічний HTTP без TLS лише для короткої перевірки з дозволеного /32, без чутливих даних. Приватна БД db:5432 має одну репліку й emptyDir. Після заміни pod дані зникають, потрібна повторна міграція через наступний upgrade. Не використовувати для постійних даних.

Усі об’єкти — звичайні ресурси Helm без post-install hook. Helm створює їх перед очікуванням. БД не залежить від вебзастосунку, Job чекає лише внутрішню БД, Django чекає схему. Отже `--wait --wait-for-jobs` не утворює циклу. Локального одноразового кластера не було. Це аналіз залежностей без живого тесту. Liveness перевіряє TCP незалежно від SQL, readiness через localhost перевіряє SQL. Перед тестом звірити SG, targets та відповідь через DNS з дозволеної адреси.

Один Job на ревізію чекає pg_isready і виконує migrate. Init-контейнери Django лише перевіряють migrate --check. Не запускати паралельні оновлення. Після помилки перевірити стан Job перед повтором. Порт 80 спрямований на 8000. Дочекатися DNS і здорових targets. Перевірити HTTP 200 та успішний SELECT 1.

## Перевірка NLB та HPA після окремого дозволу

1. Оператор перевіряє саме NLB цього сервісу у створеній VPC. Зберігати як докази лише кількості та стани, без ідентифікаторів. Для однопортового сервісу очікується одна група та здорові targets.

```bash
LB=$(aws elbv2 describe-load-balancers --query "LoadBalancers[?VpcId=='$VPC' && DNSName=='$HOST'].LoadBalancerArn" --output text)
[[ "$LB" == arn:*:loadbalancer/net/* ]]
TG=$(aws elbv2 describe-target-groups --load-balancer-arn "$LB" --query 'TargetGroups[0].TargetGroupArn' --output text)
[[ "$TG" == arn:*:targetgroup/* ]]
aws elbv2 describe-tags --resource-arns "$LB" --query 'length(TagDescriptions[0].Tags)'
aws elbv2 describe-target-health --target-group-arn "$TG" --query 'TargetHealthDescriptions[].TargetHealth.State'
```

2. Адміністратор звіряє сервер і контекст за розділом доступу. Перевіряє наявність Metrics Server, HPA lab-web з поточною метрикою CPU, дві готові репліки та requests 250m. Зупинитися за відсутності метрик, нестачі ресурсів, помилках або наближенні до бюджету.

```bash
kubectl -n lesson-7 get deployment,job,svc,hpa
kubectl -n lesson-7 top pods
kubectl -n lesson-7 describe hpa lab-web
```

3. Тільки у власному погодженому кластері lesson-7 запустити з кореня. Сценарій використовує ізольований .local/kubeconfig і виключно внутрішню адресу lab-web.lesson-7.svc.cluster.local з Host localhost. URL змінити аргументом неможливо. Job без токена послідовно запускає 1, 2, 4, 6, 4, 2, 1 потоків на 30 секунд кожен, до 10 запитів/с на потік. Загальна межа Job 255 с. Для дострокового припинення Ctrl+C, перевірити видалення lab-hpa-check у namespace lesson-7.

```bash
python3 scripts/hpa_lab.py --approved-lesson-7
```

4. Кожні 15 с фіксуються CPU, фактичні та бажані репліки. Після завершення ще 24 виміри для стабілізації. У приватному .local/hpa-*.jsonl перевірити over70 (понад 175m у середньому), minObserved, maxObserved, часові мітки й кількість нових SuccessfulRescale. Порівняти з початковим станом та поверненням до мінімуму. Якщо missing ненульовий, зазначити прогалини. Перетин порога не гарантує масштабування через допуск HPA та вікно стабілізації. Без реального зростання current і подій не заявляти про успіх. Сценарій ще не запускався.

## Погоджене прибирання

Спочатку перевірити цільовий кластер та наявність резервних копій. Видалення релізу знищує дані PostgreSQL.

```bash
helm uninstall lab -n lesson-7 --wait --timeout 10m
kubectl -n lesson-7 wait --for=delete service/lab-web --timeout=5m
aws elbv2 describe-load-balancers --query "length(LoadBalancers[?VpcId=='$VPC'])"
aws elbv2 describe-target-groups --query "length(TargetGroups[?VpcId=='$VPC'])"
```

Якщо NLB, його target groups або мережеві інтерфейси залишилися, зупинитися й перевірити finalizers та контролер. Не видаляти контролер завчасно. Далі лише для власних ресурсів цього запуску.

```bash
kubectl delete namespace lesson-7
kubectl delete -f .local/metrics.yaml
helm uninstall aws-load-balancer-controller -n kube-system --wait
```

Тепер власник від’єднує і видаляє лише свою політику контролера за IAM.md. Далі ecr-user очищує ECR.

```bash
aws ecr batch-delete-image --repository-name lesson-7-ecr --image-ids imageTag="$TAG"
aws ecr list-images --repository-name lesson-7-ecr
```

Видалити інші власні теги й digest лише після звірки. ECR має бути порожнім. Перенести **весь** стан на локальний backend перед видаленням сховища. Не застосовувати -reconfigure замість міграції.

```bash
test "$BUCKET" = "$(terraform output -raw bucket_name)"
mv backend.tf .local/backend.tf.saved
terraform init -migrate-state
terraform state list
VOLUMES=$(aws ec2 describe-instances --filters "Name=vpc-id,Values=$VPC" --query 'Reservations[].Instances[].BlockDeviceMappings[].Ebs.VolumeId' --output text)
test -n "$VOLUMES"
NAT=$(terraform output -raw nat_gateway_id)
terraform plan -destroy -target=module.eks -target=module.ecr
terraform destroy -target=module.eks -target=module.ecr
aws eks wait cluster-deleted --name "$CLUSTER"
aws ec2 describe-network-interfaces --filters "Name=vpc-id,Values=$VPC" --query 'NetworkInterfaces[].InterfaceType'
```

Дочекатися зникнення ENI кластера, вузлів і балансувальника. ENI самого NAT до видалення VPC очікуваний. Terraform чекає видалення NAT до 30 хв перед звільненням EIP і підмереж. Якщо DisassociateAddress повертає 403, дочекатися стану deleted для NAT і перевірити відсутність AssociationId на власному EIP. Лише тоді побудувати новий план видалення залишку VPC. За DependencyViolation або таймауту перевірити асинхронне видалення й повторити перегляд плану без ручного видалення чужих ENI.

```bash
terraform plan -destroy -target=module.vpc
terraform destroy -target=module.vpc
aws ec2 describe-nat-gateways --filter "Name=nat-gateway-id,Values=$NAT" --query 'NatGateways[].State'
terraform state list
```

Звірити, що локально залишився тільки module.s3_backend. У консолі S3 відкрити саме перевірений bucket цього запуску, увімкнути Show versions, перевірити список і видалити всі версії та delete markers лише власного ключа lesson-7/terraform.tfstate. За наявності сторонніх об’єктів зупинитися. Не видаляти актуальний локальний стан. Перевірити відсутність блокувань.

```bash
terraform plan -destroy
terraform destroy
terraform state list
```

Перевірити відсутність NLB, EIP, NAT, ENI, EC2, EBS, EKS, ECR, ролей, OIDC, S3 і таблиці блокувань, пізніше перевірити Billing. Після teardown потрібні повторний bootstrap, rebuild і push образу, нові kubeconfig, IRSA, Secret, міграції та DNS.

### Контроль після видалення

Оператор перевіряє збережені в сесії ідентифікатори. Перед видаленням вузлів локально записати ID їхніх дисків за EC2 DescribeInstances і звірити з інстансами вузлів у цій VPC. Для EBS після видалення перевірити кожен такий том через фільтр volume-id. Усі лічильники нижче мають бути нульовими. Для EKS попередній waiter має завершитися успішно, NAT має бути deleted або відсутній. Для ECR, S3, DynamoDB і IAM очікувати лише відповідний NotFound, NoSuchBucket, ResourceNotFoundException або NoSuchEntity. AccessDenied чи таймаут не є доказом видалення. Власник додатково перевіряє відсутність OIDC, політики контролера, залишків EBS та витрати в Billing.

§§§bash
for volume in $VOLUMES; do
  aws ec2 describe-volumes --filters "Name=volume-id,Values=$volume" --query 'length(Volumes)'
done
aws ec2 describe-vpcs --filters "Name=vpc-id,Values=$VPC" --query 'length(Vpcs)'
aws ec2 describe-network-interfaces --filters "Name=vpc-id,Values=$VPC" --query 'length(NetworkInterfaces)'
aws ec2 describe-addresses --filters "Name=allocation-id,Values=$EIP" --query 'length(Addresses)'
aws ec2 describe-instances --filters "Name=vpc-id,Values=$VPC" --query "length(Reservations[].Instances[?State.Name!='terminated'][])"
§§§

Виконувати діагностику окремо, по одній команді поза сесією з set -e. Не публікувати повідомлення про помилки.

§§§bash
aws ecr describe-repositories --repository-names lesson-7-ecr --query 'length(repositories)'
aws s3api get-bucket-location --bucket "$BUCKET" --query LocationConstraint
aws dynamodb describe-table --table-name lesson-7-locks --query Table.TableStatus
for suffix in cluster worker aws-node aws-load-balancer-controller; do
  aws iam get-role --role-name "lesson-7-$suffix" --query 'Role.RoleName'
done
§§§
