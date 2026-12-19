# neoversity-devops

## Домашня робота №5. Інфраструктура AWS у Terraform

Корінь репозиторію у гілці `lesson-5` є кореневим модулем Terraform. Усі ресурси розміщено в `us-west-2`. Використовуйте стандартний workspace `default`.

**Витрати AWS.** NAT Gateway оплачується за час роботи та оброблений трафік. Також можливі витрати на публічну IPv4-адресу, міжзонний трафік, зберігання образів ECR і версій стану S3, запити S3 та DynamoDB. Перед розгортанням перевірте бюджет. Після завершення роботи видаліть навчальні ресурси за інструкцією нижче.

### Результати практичної перевірки

Тестування виконано в Ubuntu WSL з Terraform 1.17.3 та AWS Provider 6.75.0.

| Етап | Результат |
|---|---|
| Початкова перевірка | `terraform init -backend=false` та `terraform validate` виконано успішно |
| Bootstrap | Створено 5 ресурсів із локальним станом |
| Віддалений стан | Стан перенесено в S3, блокування через DynamoDB працювало |
| Розгортання | Додано 18 мережевих ресурсів та 2 ресурси ECR, разом 25 |
| Повторний план | `No changes` — конфігурація відповідала розгорнутій інфраструктурі |
| Очищення | Видалено всі 25 ресурсів. У локальному стані залишилося 0 ресурсів |

### Структура

```text
.
├── main.tf          # Root inputs and module calls
├── backend.tf       # Partial S3 backend configuration
├── versions.tf      # Terraform and AWS provider constraints
├── outputs.tf       # Root outputs
├── .terraform.lock.hcl
├── .gitignore
├── README.md
└── modules/
    ├── s3-backend/  (s3.tf, dynamodb.tf, variables.tf, outputs.tf)
    ├── vpc/         (vpc.tf, routes.tf, variables.tf, outputs.tf)
    └── ecr/         (ecr.tf, variables.tf, outputs.tf)
```

### Архітектура

**Модуль `s3-backend`** створює бакет із префіксом `vademandr-neoversity-lesson5-` та унікальним суфіксом від провайдера AWS. Увімкнено версіонування, SSE-S3 (AES256) і всі чотири параметри Block Public Access. Таблиця `terraform-locks` використовує режим `PAY_PER_REQUEST` і рядковий ключ розділу `LockID`. Блокування захищає стан від одночасного запису. Виходи — `bucket_name`, `bucket_url` (HTTPS, доступ приватний), `table_name`.

**Модуль `vpc`** створює мережу `lesson-5-vpc` з CIDR `10.0.0.0/16`, підтримкою DNS і DNS-іменами хостів. Ключі мапи підмереж відповідають зонам доступності.

| Зона | Публічна підмережа | Приватна підмережа |
|---|---|---|
| us-west-2a | 10.0.1.0/24 | 10.0.4.0/24 |
| us-west-2b | 10.0.2.0/24 | 10.0.5.0/24 |
| us-west-2c | 10.0.3.0/24 | 10.0.6.0/24 |

Кожна підмережа має явну асоціацію з однією з двох таблиць маршрутів. Публічна таблиця спрямовує `0.0.0.0/0` через Internet Gateway. Приватна спрямовує цей трафік через один публічний NAT Gateway з Elastic IP у `us-west-2a`. Це зменшує кількість шлюзів, але вихід із приватних підмереж залежить від доступності цієї зони. Виходи — `vpc_id`, `public_subnet_ids`, `private_subnet_ids`, `nat_gateway_id`. Обидва списки впорядковано за назвою зони.

**Модуль `ecr`** створює приватний репозиторій `lesson-5-ecr` з AES256 і скануванням під час завантаження образу. Політика надає одному вказаному IAM-користувачу або ролі сім дій для push/pull без керування репозиторієм чи видалення образів. Інші дозволи IAM потрібно перевіряти окремо. Виходи — `repository_url` і `repository_arn`.

### Передумови та права IAM

Потрібні Terraform `~> 1.17.3`, AWS CLI v2, доступ до Terraform Registry для провайдера `hashicorp/aws ~> 6.0` і налаштований профіль AWS. Після успішної ініціалізації збережіть у системі контролю версій файл `.terraform.lock.hcl`. Ключі, локальний стан, резервні копії та плани тримайте поза Git.

- Роль розгортання повинна мати права читати, створювати, змінювати, тегувати та видаляти зазначені ресурси S3, DynamoDB, EC2/VPC і ECR. Врахуйте керування версіонуванням, шифруванням і блокуванням публічного доступу, атрибутами DNS, адресами EIP, маршрутами, асоціаціями й політикою ECR. Обмежте доступ навчальним обліковим записом і ресурсами проєкту, де це підтримує AWS.
- Для роботи зі станом потрібні `s3:ListBucket` на бакеті, `s3:GetObject` і `s3:PutObject` на ключі стану, а також `dynamodb:DescribeTable`, `GetItem`, `PutItem`, `DeleteItem` для таблиці блокувань. Для остаточного очищення потрібні окремі дозволи переглядати та видаляти версії об'єктів.
- Для входу в ECR користувачу або ролі потрібен дозвіл `ecr:GetAuthorizationToken` у власній IAM-політиці. Вкажіть ARN наявної ролі чи користувача замість прикладу. ARN сесії STS, root і шаблони зі зірочкою не приймаються.

```bash
cd ~/neoversity/lesson-5
export AWS_PROFILE=default AWS_REGION=us-west-2
export TF_VAR_ecr_principal_arn='arn:aws:iam::123456789012:role/ExampleEcrClient'
aws sts get-caller-identity --query Account --output text
terraform version
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
```

Перевірте обліковий запис, регіон і відсутність конфліктів імен `terraform-locks` та `lesson-5-ecr`. Якщо ресурси вже існують, зупиніться та з'ясуйте, хто керує їхнім станом. Команда `init -backend=false` пропускає ініціалізацію сховища. Для першого розгортання потрібен окремий крок із локальним станом.

### 1. Початкове створення сховища (bootstrap)

Виконайте один раз у чистій робочій копії без наявного стану. Перед перейменуванням переконайтеся, що файл призначення відсутній. Не перемикайте гілку та не комітьте тимчасове переміщення `backend.tf`. При помилці зупиніться й збережіть стан.

```bash
umask 077
mv -n backend.tf backend.tf.disabled
terraform init
terraform workspace show
terraform plan -target=module.s3_backend -out=bootstrap.tfplan
terraform show bootstrap.tfplan
```

Перевірте, що план лише створює бакет, три його конфігурації та таблицю. Застосування збереженого плану не запитує додаткового підтвердження. Обмеження `-target` потрібне лише для початкового створення сховища.

```bash
terraform apply bootstrap.tfplan
terraform state list
BUCKET="$(terraform output -raw bucket_name)"
echo "$BUCKET"
BACKUP_DIR="$(mktemp -d "$HOME/lesson5-state.XXXXXXXX")"
cp terraform.tfstate "$BACKUP_DIR/bootstrap.tfstate"
terraform state list > "$BACKUP_DIR/bootstrap.list"
aws s3api get-bucket-versioning --bucket "$BUCKET" --query Status --output text
```

Збережіть ім'я бакета для повторного підключення. Перевірте, що статус дорівнює `Enabled`. Після першого ввімкнення версіонування зачекайте 15 хвилин перед записом стану в S3. Зберігайте резервні копії у захищеному місці.

### 2. Міграція до S3

Terraform ініціалізує backend до обчислення виходів модулів, тому ім'я бакета передається через `-backend-config`. Ключ — `lesson-5/terraform.tfstate`, регіон — `us-west-2`, `encrypt = true`. Terraform 1.17.3 підтримує `dynamodb_table` із попередженням про застарілий параметр. Проєкт зберігає блокування через DynamoDB.

```bash
mv -n backend.tf.disabled backend.tf
terraform init -migrate-state -backend-config="bucket=${BUCKET:?}"
terraform state list > "$BACKUP_DIR/migrated.list"
diff -u "$BACKUP_DIR/bootstrap.list" "$BACKUP_DIR/migrated.list"
terraform output -raw bucket_name
aws s3api head-object --bucket "$BUCKET" --key lesson-5/terraform.tfstate --query ServerSideEncryption
```

Підтвердьте копіювання з локального стану в S3. Звірте п'ять адрес ресурсів та ім'я бакета. Очікуване шифрування — `AES256`. Якщо стан порожній або відрізняється, припиніть роботу. Не використовуйте `-reconfigure` для перенесення даних.

Для нової робочої копії з уже наявним віддаленим станом пропустіть bootstrap. Встановіть `BUCKET` у точне збережене ім'я, задайте профіль та ARN і виконайте `terraform init -backend-config="bucket=${BUCKET:?}"`, потім перевірте `terraform state list`.

### 3. Повне розгортання

```bash
terraform validate
terraform plan -out=lesson5.tfplan
terraform show lesson5.tfplan
```

Перевірте підмережі, маршрути, ARN у політиці ECR та відсутність заміни сховища. Після перевірки виконайте наступні команди.

```bash
terraform apply lesson5.tfplan
terraform output
terraform plan
```

Повторний план має показати відсутність змін.

### 4. Видалення VPC та ECR зі збереженням віддаленого стану

Зупиніть CI та інші запуски Terraform. Перевірте обліковий запис, регіон, workspace і список ресурсів. Переконайтеся, що бакет і таблиця належать лише цьому проєкту. Збережіть потрібні образи та очистьте навчальний репозиторій ECR, якщо він непорожній. Перед кожним наступним кроком перевіряйте результат попереднього. У разі помилки зупиніться.

```bash
umask 077
BUCKET="$(terraform output -raw bucket_name)"
BACKUP_DIR="$(mktemp -d "$HOME/lesson5-state.XXXXXXXX")"
terraform state pull > "$BACKUP_DIR/full.tfstate"
terraform state list
terraform plan -destroy -target=module.vpc -target=module.ecr -out=cleanup.tfplan
terraform show cleanup.tfplan
```

Перевірте, що план видаляє лише 20 ресурсів VPC та ECR. Вибір модулів через `-target` потрібен для поетапного видалення зі збереженням сховища стану. Виконайте перевірений план.

```bash
terraform apply cleanup.tfplan
terraform state list
```

#### Що сталося з Elastic IP

Під час тестування Terraform спробував від’єднати Elastic IP, але роль не мала дозволу `ec2:DisassociateAddress`. У стані залишилися 6 ресурсів — адреса та 5 ресурсів сховища. Після видалення публічного NAT Gateway AWS автоматично від’єднав адресу. Саме від’єднання ще не звільняє її з облікового запису. Після перевірки прив’язки повторний запуск Terraform успішно звільнив адресу через `ec2:ReleaseAddress`.

Якщо помилка повториться, перевірте ID адреси та відсутність `AssociationId`. Якщо адреса досі прив’язана, зупиніться й перевірте стан NAT Gateway. Після автоматичного від’єднання підготуйте новий план і переконайтеся, що він видаляє лише `module.vpc.aws_eip.nat`. Не використовуйте попередній план після часткового видалення.

```bash
terraform state show module.vpc.aws_eip.nat
aws ec2 describe-addresses --filters Name=tag:Name,Values=lesson-5-vpc-nat-eip \
  --query 'Addresses[].{Allocation:AllocationId,Association:AssociationId}'
```

Лише для повторної спроби після підтвердження від’єднання виконайте такі команди з перевіркою плану перед застосуванням.

```bash
terraform plan -destroy -target=module.vpc.aws_eip.nat -out=eip-cleanup.tfplan
terraform show eip-cleanup.tfplan
terraform apply eip-cleanup.tfplan
```

### 5. Зворотна міграція з S3 до локального стану

Переконайтеся, що залишилося рівно 5 ресурсів `module.s3_backend`. Збережіть актуальну копію стану окремо від початкової. Перевірте, що в корені немає конфліктного локального стану або файлу `backend.tf.disabled`. Залиште каталог `.terraform` на місці.

```bash
terraform state list > "$BACKUP_DIR/remote.list"
cat "$BACKUP_DIR/remote.list"
terraform state pull > "$BACKUP_DIR/remote.tfstate"
test -s "$BACKUP_DIR/remote.tfstate"
mv -n backend.tf backend.tf.disabled
terraform init -migrate-state
```

Підтвердьте копіювання з S3 до локального сховища. Звірте адреси ресурсів і назву бакета. Якщо будь-яка перевірка не пройшла, не очищайте S3.

```bash
test -s terraform.tfstate
terraform state list > "$BACKUP_DIR/local.list"
diff -u "$BACKUP_DIR/remote.list" "$BACKUP_DIR/local.list"
test "$(terraform output -raw bucket_name)" = "${BUCKET:?}"
```

### 6. Видалення версій стану та сховища

Для очищення потрібні `s3:ListBucketVersions` і `s3:DeleteObjectVersion`. Видалення без ID версії створює маркер видалення, а попередні версії залишаються в бакеті. Спочатку перегляньте весь перелік.

```bash
aws s3api list-object-versions --bucket "${BUCKET:?}" \
  --query '{Versions:Versions[].[Key,VersionId],Markers:DeleteMarkers[].[Key,VersionId]}' --output json
```

1. Якщо є сторонні ключі або немає перевіреної резервної копії, зупиніться.
2. У консолі S3 відкрийте саме перевірений бакет, перейдіть до `lesson-5/` та увімкніть **Show versions**.
3. Для `lesson-5/terraform.tfstate` виберіть усі версії та маркери видалення. Перевірте ключі й підтвердьте остаточне видалення. Цю дію неможливо скасувати.
4. Повторіть команду перегляду. Обидва списки мають бути порожніми або `null`. Сам бакет і таблицю залиште під керуванням Terraform.

Побудуйте план із локального стану та переконайтеся, що він видаляє лише 5 ресурсів сховища.

```bash
terraform plan -destroy -out=backend-cleanup.tfplan
terraform show backend-cleanup.tfplan
```

Застосуйте перевірений план. Для інтерактивного видалення можна замість збереженого плану виконати `terraform destroy` з повторною перевіркою змін. Оберіть лише один спосіб.

```bash
terraform apply backend-cleanup.tfplan
terraform state list
```

Після успіху список порожній. Перевірте в AWS видалення NAT Gateway, звільнення Elastic IP, видалення VPC, ECR, бакета й таблиці. Відновіть конфігурацію командою `mv -n backend.tf.disabled backend.tf`. Для нового розгортання почніть із bootstrap у чистій робочій копії.

Довідка — [S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3), [політики ECR](https://docs.aws.amazon.com/AmazonECR/latest/userguide/repository-policies.html), [видалення NAT Gateway](https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_DeleteNatGateway.html), [видалення версій об’єктів S3](https://docs.aws.amazon.com/AmazonS3/latest/userguide/DeletingObjectVersions.html).
