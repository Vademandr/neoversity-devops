# Доступ і кошторис lesson-7

Це перелік для перевірки власником, а не політика для автоматичного застосування. Не використовувати root, довготривалі ключі чи AdministratorAccess. Перевірити SCP, permissions boundary, session policies, квоти та явні заборони. У попередньому аудиті STS працював, але `eks:ListClusters` повернув AccessDenied. Це не встановлює причину, права створення чи доступність EKS на Free Plan.

## Мінімальний порядок для власника в консолі

1. Увійти під уповноваженою адміністративною роллю з MFA. Не працювати під root і не створювати ключі. У Billing → Free Tier та Credits перевірити поточний план, доступність сервісів, залишок, строк і покриття кредитів. Попередній CLI-запит заборонений. У [калькуляторі](https://calculator.aws/) перерахувати Oregon з урахуванням часу створення і прибирання. Пропозиція лише після окремої згоди — витратити не більше 5 USD кредитів, із запасом на видалення. Узгодити час зупинки. Budget alert надходить із затримкою і не є hard cap. За невизначеності не запускати.
2. У Service Quotas для us-west-2 звірити фактичне використання і доступний запас для EKS, груп вузлів, щонайменше 4 стандартних On-Demand vCPU плюс можливий запас оновлення, VPC, EIP, NAT у зоні a, NLB, target groups і ENI. В IAM перевірити глобальні квоти ролей, OIDC, managed policies. У IAM → Users → ecr-user → Permissions перевірити прямі й успадковані політики, inline, boundary, а в Organizations — SCP. [Типова квота](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_iam-quotas.html) прямих managed policies користувача 10, регульована до 20. Перевірити фактичну квоту та наявність п’яти вільних місць з урахуванням уже прикріплених політик ДЗ7. Якщо бракує, зупинитися. Не від’єднувати попередні ДЗ.
3. Локальні чернетки вже підготовлено. З кореня lesson-7 перевірити `python3 -B tests/helper.py --private`. Лише за відсутності чернеток запускати `python3 -B scripts/prepare_iam.py`. Єдиний виклик AWS — STS GetCallerIdentity для точного IAM користувача ecr-user. Скрипт формує випадкове ім’я bucket, зберігає його в lesson-7-storage.json та не перевіряє глобальну доступність імені. П’ять політик і окремий документ довіри мають режим 0600. Не додавати .local до Git. Не копіювати їх у чат.
4. У IAM → Roles перевірити, що lesson-7-kube-admin вільна. Create role → Custom trust policy → вставити тільки `.local/iam/trust/lesson-7-kube-admin.json` → Next → не вибирати permissions policies → Next → lesson-7-kube-admin → Create role. Перевірити Trust relationships, єдиний principal — точний IAM ARN ecr-user, єдина дія — sts:AssumeRole. У Permissions має бути нуль політик. Не створювати користувача або ключів. Якщо роль існує, спочатку перевірити її призначення і довіру. Цю роль створює та видаляє лише власник, вона поза Terraform. У разі повторного створення ролі відновити також відповідний access entry.
5. У IAM → Policies → Create policy → JSON для кожного рядка вставити вміст відповідної локальної чернетки, перевірити результати IAM Access Analyzer на вкладках помилок і попереджень, виправити помилки та розглянути кожне застереження до Next → Create policy. Для існуючої однойменної політики спочатку порівняти версію та всіх споживачів. Не змінювати спільні політики. У Users → ecr-user → Add permissions → Attach policies directly вибрати тільки ці п’ять і перевірити підсумок.

| Назва customer managed policy | Файл у .local/iam |
|---|---|
| lesson-7-storage | lesson-7-storage.json |
| lesson-7-network | lesson-7-network.json |
| lesson-7-registry | lesson-7-registry.json |
| lesson-7-cluster | lesson-7-cluster.json |
| lesson-7-roles | lesson-7-roles.json |

Копіювати вручну по одному документу з WSL. Запускати лише потрібний рядок, вставляти безпосередньо в IAM. Уникати хмарної синхронізації буфера та очистити історію після завершення. Перший рядок лише для Custom trust policy. Наступні п’ять — окремі customer managed policies з таблиці.

```bash
bash scripts/copy_iam.sh trust
bash scripts/copy_iam.sh storage
bash scripts/copy_iam.sh network
bash scripts/copy_iam.sh registry
bash scripts/copy_iam.sh cluster
bash scripts/copy_iam.sh roles
```

6. У IAM → Roles перевірити точні назви AWSServiceRoleForAmazonEKS, AWSServiceRoleForAmazonEKSNodegroup, AWSServiceRoleForAutoScaling, AWSServiceRoleForElasticLoadBalancing. Відповідні сервіси — eks.amazonaws.com, eks-nodegroup.amazonaws.com, autoscaling.amazonaws.com, elasticloadbalancing.amazonaws.com. Для відсутньої ролі обрати Create role → AWS service і відповідний service-linked use case, якщо доступний. Інакше використати наведену нижче команду тільки для підтверджено відсутньої ролі. Не створювати звичайні ролі з подібними назвами й не видаляти спільні SLR. [EKS](https://docs.aws.amazon.com/eks/latest/userguide/using-service-linked-roles-eks.html) та [managed nodes](https://docs.aws.amazon.com/eks/latest/userguide/using-service-linked-roles-eks-nodegroups.html) мають різні SLR.
7. Тільки після окремо погодженого Terraform та появи lesson-7-aws-load-balancer-controller перевірити її OIDC trust. За README звірити офіційний JSON v3.6.3 і SHA256. Через Policies створити lesson-7-lbc саме з цього JSON, а не з owner-controller.json. Roles → lesson-7-aws-load-balancer-controller → Add permissions → Attach policies → lesson-7-lbc. Перевірити прив’язку до цієї ролі. Після видалення NLB і контролера від’єднати політику, переконатися, що немає інших споживачів, видалити лише створену для цієї роботи політику до видалення ролі Terraform.

### Необов’язковий CLI власника

Лише за наявності окремого авторизованого профілю owner-lab із тимчасовою сесією MFA та дозволами на відповідні дії. Якщо його немає, залишитися в консолі. Не використовувати ecr-user або root. Спочатку звірити акаунт і роль локально, без публікації. Валідація не створює політик. Кожен набір findings потребує перегляду. Для створення та прикріплення п’яти політик використовувати крок 5.

```bash
set -euo pipefail
owner_cli() { aws --profile owner-lab --region us-west-2 "$@"; }
[[ "$(owner_cli sts get-caller-identity --query Arn --output text)" == arn:aws:sts::*:assumed-role/* ]]
owner_cli iam list-attached-user-policies --user-name ecr-user --query 'length(AttachedPolicies)'
for name in storage network registry cluster roles; do
  owner_cli accessanalyzer validate-policy --policy-type IDENTITY_POLICY     --policy-document "file://.local/iam/lesson-7-$name.json" --query 'findings[].[findingType,issueCode]'
done
```

Для однієї відсутньої SLR ввести сервіс із кроку 6. За AccessDenied зупинитися.

```bash
read -rp 'Verified missing service: ' SERVICE
case "$SERVICE" in
  eks.amazonaws.com|eks-nodegroup.amazonaws.com|autoscaling.amazonaws.com|elasticloadbalancing.amazonaws.com)
    owner_cli iam create-service-linked-role --aws-service-name "$SERVICE" --query Role.RoleName ;;
  *) exit 1 ;;
esac
```

Альтернатива кроку 7 лише для нової політики після перевірки ролі й файлу.

```bash
ROLE_NAME=lesson-7-aws-load-balancer-controller
owner_cli iam get-role --role-name "$ROLE_NAME" --query Role.RoleName
echo '16f232c9d9f79366fe949c4550ad517a202380058a9e48d45a4e215044a20a6a  .local/lbc.json' | sha256sum -c -
POLICY=$(owner_cli iam create-policy --policy-name lesson-7-lbc --policy-document file://.local/lbc.json --query Policy.Arn --output text)
owner_cli iam attach-role-policy --role-name "$ROLE_NAME" --policy-arn "$POLICY"
```

Лише на етапі погодженого прибирання в тій самій перевіреній сесії після кроку видалення контролера.

```bash
owner_cli iam detach-role-policy --role-name "$ROLE_NAME" --policy-arn "$POLICY"
test "$(owner_cli iam get-policy --policy-arn "$POLICY" --query Policy.AttachmentCount --output text)" = 0
owner_cli iam delete-policy --policy-arn "$POLICY"
```

### Перевірка меж

[Умова iam:PassedToService](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_iam-condition-keys.html#ck_PassedToService) описує кінцевий сервіс. [Роль вузла](https://docs.aws.amazon.com/eks/latest/userguide/create-node-role.html) приймає EC2, для worker у поточному шаблоні вказано ec2.amazonaws.com. **Цього під час реального запуску виявилося недостатньо**. CreateNodegroup повернув AccessDeniedException на iam:PassRole. До повторного запуску власнику слід звірити активну версію lesson-7-roles, точний ARN lesson-7-worker, подію CreateNodegroup у CloudTrail та контекст передачі ролі в IAM Policy Simulator. Код відмови сам по собі не встановлює значення ключа. Не розширювати доступ на інші ролі. Не плутати з SLR eks-nodegroup.amazonaws.com. Це висновок із документації, симуляцію конкретного акаунта не виконано. Перевірити в симуляторі дозволений і сторонній ARN. Оператор не отримує створення або редагування IAM policy чи призначення прав користувачам. AttachRolePolicy і DetachRolePolicy обмежені конкретними парами роль–AWS managed policy для Terraform.

[Backend S3](https://developer.hashicorp.com/terraform/language/backend/s3) використовує ListBucket, GetObject і PutObject на стан, DynamoDB DescribeTable, GetItem, PutItem, DeleteItem. DeleteObject для стану не потрібен. Видалення версій лише власником. Перед очищенням EC2 перевірити DisassociateRouteTable, DeleteRoute, DeleteRouteTable, DeleteNatGateway, ReleaseAddress, DetachInternetGateway, DeleteInternetGateway, DeleteSubnet і DeleteVpc з тегом Project. ENI сервісів мають зникнути після видалення сервісів. Не додавати ручне DeleteNetworkInterface. ELBv2 DescribeLoadBalancers, DescribeTargetGroups, DescribeTargetHealth, DescribeTags в SAR не підтримують ресурсний ARN. Обмеження регіоном не ізолює інші балансувальники, тому в командах звужено вибір за VPC і DNS.

## Шаблони дозволів для ecr-user

Політики ДЗ5 обмежені попередніми іменами й не надають доступу до ДЗ7. Власник має перевірити сумарні права, включно з уже прикріпленими політиками. Не застосовувати шаблони автоматично. JSON у [policies](policies) визначає точні дії. Кожен файл призначений для окремої customer managed policy, не для спільної inline policy. Перевірити ліміти кількості політик та 6144 символи після заміни. Для постійної роботи віддавати перевагу короткочасній сесії погодженої ролі.

| Файл | Створення | Читання | Зміни | Видалення |
|---|---|---|---|---|
| [storage](policies/storage.json) | Точний bucket і lesson-7-locks | Метадані, стан, блокування | Versioning, SSE, блокування публічного доступу, запис стану, PutItem | DeleteItem для lock і checksum, DeleteTable, DeleteBucket |
| [network](policies/network.json) | VPC, IGW, EIP, NAT, підмережі, таблиці маршрутів з RequestTag | Describe, зокрема VpcAttribute | Маршрути, асоціації, DNS, публічні адреси підмереж | Відв'язування, видалення за ResourceTag, ReleaseAddress |
| [registry](policies/registry.json) | lesson-7-ecr | Образи, policy, теги | Публікація, scanning, repository policy | BatchDeleteImage, DeleteRepositoryPolicy, DeleteRepository |
| [cluster](policies/cluster.json) | Кластер з тегом проєкту, група, три add-on, access entry | Версії, оновлення, статуси | Конфігурація, прив’язка політики Kubernetes | Відв’язати доступ, видалити add-on, групу, entry і кластер |
| [roles](policies/roles.json) | Чотири іменовані ролі і OIDC | Метадані та зв’язки | Лише визначені managed policies і PassRole | Detach перед DeleteRole, потім OIDC |

Окремо для власника, **не прикріплювати ecr-user**. [owner-service-linked](policies/owner-service-linked.json) потрібен лише для відсутніх сервісних ролей. Власник створює їх завчасно для EKS, managed nodes, Auto Scaling та ELB. [owner-controller](policies/owner-controller.json) керує тільки lesson-7-lbc та її прив’язкою до ролі контролера. [owner-cleanup](policies/owner-cleanup.json) дозволяє перегляд версій і видалення версій одного ключа лише після зворотної міграції. Для консолі може знадобитися окремий доступ до навігації.

### Заповнення і перевірка

1. У шаблонах підставляються тільки номер акаунта з STS та погоджений формат імені bucket. Використовувати лише default workspace. Для DynamoDB дозволені тільки ключі bucket/lesson-7/terraform.tfstate та його суфікс -md5.
2. [Політика довіри](trust/lesson-7-kube-admin.json) зберігається окремо від identity policies. Оператор отримує sts:AssumeRole лише на lesson-7-kube-admin свого акаунта. CreateRole, PassRole і керування цією роллю не надаються. Адміністрування лише кластера lesson-7 з’явиться після створення EKS access entry Terraform. До того відкриття EKS console не доводить доступ до кластера. Для повторного запуску потрібна нова згода на бюджет.
3. Перевірити відсутність незаповнених маркерів, валідність JSON та IAM Access Analyzer в акаунті власника. Симулювати всі етапи з контекстом регіону, тегів, principal і PassedToService та негативні випадки для інших ресурсів. Не розширювати дозволи за замовчуванням. Створення ролі дозволяє визначати trust, тому власник має перевірити план, межі дозволів і за потреби обрати окрему контрольовану сесію для цього етапу. Зміна trust існуючих ролей не делегується.
4. Єдині Resource `*` у цих шаблонах — EC2 Describe без ARN, чотири ELBv2 Describe без підтримки ARN, ECR GetAuthorizationToken та EKS ListClusters, DescribeClusterVersions, DescribeAddonVersions, CreateCluster. Усі обмежені aws:RequestedRegion. CreateCluster не підтримує обмеження імені через ARN, отже додатково контролювати ім’я через рев’ю плану. Для створення node group та add-on scope є кластер, для зміни та видалення — дочірні ARN. Для OIDC UUID невідомий до створення, після нього звузити регіональний шаблон до точного issuer. Не прибирати Project під час роботи.

Локальний контроль за [AWS Service Authorization Reference](https://docs.aws.amazon.com/service-authorization/latest/reference/service-reference.html) перевіряє назви дій, типи ARN та сервісні condition keys. Він не доводить повноту прав провайдера, залежних API чи фактичну авторизацію. Для повторення з кореня проєкту без автентифікації AWS виконати

```bash
refs=$(mktemp -d)
for service in ec2 eks iam s3 dynamodb ecr elasticloadbalancing sts; do
  curl -fsSL "https://servicereference.us-east-1.amazonaws.com/v1/$service/$service.json" -o "$refs/$service.json"
done
python3 tests/policies.py "$refs"
```

## Довіра і делегування

- `lesson-7-cluster` довіряє тільки eks.amazonaws.com через sts:AssumeRole, має AmazonEKSClusterPolicy. `lesson-7-worker` довіряє тільки ec2.amazonaws.com, має [AmazonEKSWorkerNodePolicy і AmazonEC2ContainerRegistryPullOnly](https://docs.aws.amazon.com/eks/latest/userguide/create-node-role.html). Без ECR push і прав контролера.
- Окремі дозволи iam:PassRole на точний ARN cluster з iam:PassedToService=eks.amazonaws.com і worker для EC2 (ec2.amazonaws.com). Для add-on дозволено лише lesson-7-aws-node до eks.amazonaws.com. Для ролі контролера PassRole не потрібен. Не видавати PassRole для довільних ролей. IRSA використовує вебідентичність.
- `lesson-7-aws-node` отримує AmazonEKS_CNI_Policy. `lesson-7-aws-load-balancer-controller` отримує окрему [офіційну політику v3.6.3](https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v3.6.3/docs/install/iam_policy.json) після перевірки власником. Обидві ролі довіряють через sts:AssumeRoleWithWebIdentity лише OIDC провайдеру створеного кластера з aud=sts.amazonaws.com та точним sub=system:serviceaccount:kube-system:aws-node або system:serviceaccount:kube-system:aws-load-balancer-controller відповідно.
- Оператор контролера перевіряє iam:CreatePolicy, GetPolicy, GetPolicyVersion, ListPolicyVersions, AttachRolePolicy, DetachRolePolicy, DeletePolicy для lesson-7-lbc та ролі контролера. Контролеру потрібні читання метаданих мережі, CreateSecurityGroup, AuthorizeSecurityGroupIngress, RevokeSecurityGroupIngress, DeleteSecurityGroup, читання метаданих ELB, CreateLoadBalancer, CreateTargetGroup, CreateListener, RegisterTargets, DeregisterTargets, AddTags, DeleteListener, DeleteTargetGroup, DeleteLoadBalancer та інші дії з версійного JSON з його умовами. Не переносити ці права на Django.
- IAM principal з access entry отримує AmazonEKSClusterAdminPolicy лише в цьому кластері для CRD, RBAC і системних компонентів. Це привілейований доступ Kubernetes, окремий від оператора AWS. Автоматичного адміндоступу творця немає.

## Рішення власника перед витратами

Перевірити в Billing тип і строк [Free Plan](https://aws.amazon.com/free/), доступ до EKS, NAT, NLB і EC2, залишок, строк та покриття кредитів, квоту vCPU, EIP і доступність t3.medium у потрібних зонах. Зупинитися, якщо потрібна зміна плану. Узгодити бюджет і час видалення. Сповіщення бюджету не зупиняють ресурси.

Орієнтир у USD за годину за прикладами AWS, без кредитів і податків, не оферта для Oregon. [EKS standard](https://aws.amazon.com/eks/pricing/) 0,10 + [два T3](https://aws.amazon.com/ec2/instance-types/t3/) ≈ 2 × 0,042 + [один NAT і чотири публічні IPv4](https://aws.amazon.com/vpc/pricing/) ≈ 0,045 + 4 × 0,005 + [NLB](https://aws.amazon.com/elasticloadbalancing/pricing/) ≈ 0,0225 дають близько **0,27 USD/год або 6,52 USD/добу** до змінних витрат. Припущено по одній адресі NLB на три зони й одну EIP NAT. Додатково EBS, NLCU, обробка NAT, міжзонний трафік, вихідні дані, CPU credits, ECR, S3 та DynamoDB. Перед запуском перерахувати для us-west-2 у [AWS Calculator](https://calculator.aws/).
