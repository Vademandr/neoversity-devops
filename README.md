# Terraform-модуль для Amazon RDS та Aurora

Коренева конфігурація розгортає VPC у `us-west-2` та одну приватну базу даних. За замовчуванням це PostgreSQL на RDS з диском gp3 на 20 ГіБ. Модуль VPC створює три пари підмереж у різних зонах доступності. База використовує лише приватні підмережі. NAT Gateway вимкнено. Модулі EKS, ECR, Jenkins та Argo CD з уроку 8–9 залишено для повторного використання. Поточний запуск їх не створює.

## Приклад підключення

У кореневому [main.tf](main.tf) модуль уже підключено. Для іншого проєкту з сумісним модулем VPC можна використати такий блок.

```hcl
module "rds" {
  source         = "./modules/rds"
  name           = "orders"
  vpc_id         = module.vpc.vpc_id
  subnet_ids     = module.vpc.private_subnet_ids
  use_aurora     = true
  engine         = "postgres"
  engine_version = null
  instance_class = "db.r6g.large"
  multi_az       = false
}
```

| use_aurora | engine | Ресурси | Порт |
|---|---|---|---|
| false | postgres | Один інстанс PostgreSQL | 5432 |
| false | mysql | Один інстанс MySQL | 3306 |
| true | postgres | Кластер aurora-postgresql та writer | 5432 |
| true | mysql | Кластер aurora-mysql та writer | 3306 |

[shared.tf](modules/rds/shared.tf) створює DB Subnet Group, Security Group та DB Parameter Group. Джерело [aws_rds_engine_version](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/rds_engine_version) визначає сімейство параметрів для вибраної версії. Для Aurora група застосовується до інстансів кластера.

Для обох рушіїв задано `max_connections = 100`. Зміна цього параметра набирає чинності після перезапуску. PostgreSQL журналює DDL (`log_statement = ddl`) та виділяє 4096 КіБ на операцію сортування або хешування (`work_mem`). Для MySQL увімкнено журнал повільних запитів (`slow_query_log = 1`) з порогом `long_query_time = 2` секунди. Перед робочим навантаженням узгодьте ліміти з обсягом пам’яті.

## Вхідні змінні

Перші три значення передає кореневий `main.tf`. Решту можна перевизначити у локальному `terraform.tfvars`.

| Змінна | Тип і стандартне значення | Призначення |
|---|---|---|
| name | string, обов’язкова | Унікальне ім’я з 2–48 символів. Починається з малої латинської літери, дозволено цифри та одинарні внутрішні дефіси. |
| vpc_id | string, обов’язкова | VPC для групи безпеки. |
| subnet_ids | list(string), обов’язкова | Приватні підмережі цієї VPC щонайменше у двох зонах. |
| use_aurora | bool, false | Перемикає [RDS](modules/rds/rds.tf) на [Aurora](modules/rds/aurora.tf). |
| engine | string, postgres | Допустимі postgres і mysql. Модуль сам вибирає назву рушія Aurora. |
| engine_version | string, null | Повна версія з каталогу AWS. За відсутності значення використовується поточна стандартна версія регіону. Для повторюваних запусків зафіксуйте її. |
| instance_class | string, null | За замовчуванням db.t4g.micro для RDS або db.r6g.large для Aurora. |
| multi_az | bool, false | Для RDS вмикає резервний інстанс. В Aurora після writer створює оплачуваний reader в іншій зоні. |
| client_security_group_id | string, null | ID наявної групи клієнта в цій VPC. Дозволяє лише TCP на порт БД. Без значення вхід закритий. |
| backup_retention_period | number, 7 | Тривалість зберігання резервних копій у днях (1–35). Для Free Tier може знадобитися 1. |
| deletion_protection | bool, false | Блокує видалення БД в AWS. Перед знищенням вимкніть і застосуйте зміну окремо. |
| final_snapshot_identifier | string, null | Унікальне ім’я фінального знімка. За замовчуванням видалення відбувається без нього. |

Обидва режими використовують шифрування сховища та зберігають автоматичні резервні копії сім днів за замовчуванням. AWS Secrets Manager керує паролем користувача `dbadmin`. Вивід `master_secret_arn` містить ідентифікатор секрету. Не записуйте пароль у Git або tfvars. Для підключення з клієнта у VPC використовуйте `endpoint` (DNS-ім’я для запису), `port` та TLS. Вивід `security_group_id` вказує групу бази. Корінь також повертає `vpc_id` та `nat_gateway_id` (null без NAT).

## Локальна перевірка

Потрібні Terraform 1.17.3, Bash і доступ до провайдера AWS 6.x. Виконуйте команди з кореня каталогу `lesson-db-module`.

```bash
terraform -chdir=bootstrap init
terraform init -backend=false
bash tests/check.sh
```

Скрипт перевіряє формат, обидві конфігурації та плани з імітацією AWS. Ці тести не створюють ресурсів і не підтверджують доступність конкретного класу у вашому регіоні.

## Запуск в AWS

Потрібен AWS CLI з налаштованим профілем та правами на керування мережею, RDS, Secrets Manager, S3 і DynamoDB. Перевірте обліковий запис. Інстанси, сховище, секрети та знімки можуть спричинити витрати.

### 1. Створіть окреме сховище стану

Єдина вхідна змінна `bootstrap` — `state_bucket_name` (обов’язковий рядок). Використовуйте унікальне ім’я зі сталим суфіксом і збережіть локальний стан bootstrap у захищеному місці. Наступні команди виконуйте в одній сесії Bash.

```bash
umask 077
export AWS_REGION=us-west-2
aws sts get-caller-identity
mkdir -p .local
export TF_VAR_state_bucket_name=neoversity-lesson-db-module-$(aws sts get-caller-identity --query Account --output text)
terraform -chdir=bootstrap init
terraform -chdir=bootstrap apply
cat >.local/state.tfbackend <<CONFIG
bucket = "$TF_VAR_state_bucket_name"
key = "lesson-db-module/terraform.tfstate"
region = "us-west-2"
encrypt = true
dynamodb_table = "lesson-db-module-locks"
CONFIG
terraform init -reconfigure -backend-config=.local/state.tfbackend
```

### 2. Виберіть режим і перевірте план

Для стандартного PostgreSQL залиште налаштування без змін. Для Aurora MySQL створіть `terraform.tfvars` з таким вмістом.

```hcl
use_aurora     = true
engine         = "mysql"
instance_class = "db.r6g.large"
multi_az       = false
```

Перевірте сумісність версії та класу. Для інших режимів підставте відповідний рушій із таблиці (`postgres`, `mysql`, `aurora-postgresql` або `aurora-mysql`) і клас інстансу.

```bash
aws rds describe-orderable-db-instance-options \
  --engine aurora-mysql --db-instance-class db.r6g.large \
  --query 'OrderableDBInstanceOptions[].EngineVersion' --output text
terraform plan -out=.local/db.tfplan
```

Щоб зафіксувати версію, скопіюйте повний рядок версії у `engine_version` в лапках і повторіть планування. Зміна класу може перервати підключення. **Перемикання use_aurora або engine може знищити поточну БД.** Terraform не переносить дані між рушіями. Для цінних даних спершу створіть резервну копію, розгорніть окрему цільову БД з іншим ім’ям і перевірте міграцію.

### 3. Застосуйте перевірений план

```bash
terraform apply .local/db.tfplan
terraform output endpoint
terraform output port
terraform state list
```

Для доступу з нової VPC створіть клієнта з окремою групою безпеки у цій мережі, задайте її ID у `client_security_group_id` та повторіть планування й застосування.

### 4. Приберіть ресурси

За потреби заздалегідь встановіть `final_snapshot_identifier` та вимкніть `deletion_protection` через окремий `terraform apply`. Збережіть той самий файл змінних до завершення очищення.

```bash
terraform plan -destroy
terraform destroy
terraform state list
```

Після успішного видалення список має бути порожнім. Перевірте в AWS залишкові знімки й секрети. Кореневий destroy залишає сховище стану. Для повного очищення спершу збережіть потрібні копії, переконайтеся, що бакет не використовують інші проєкти, та очистьте всі версії об’єктів і маркери видалення у виділеному бакеті. Лише потім виконайте `terraform -chdir=bootstrap destroy`. Для повторного запуску відновіть сховище за кроком 1.

## Результат перевірки в AWS

20 грудня 2026 року в регіоні `us-west-2` успішно створено RDS PostgreSQL 18.3 (`db.t4g.micro`) з `backup_retention_period = 1`. AWS повернув статус `available`, група параметрів була синхронізована, шифрування увімкнено, публічний доступ вимкнено та керований секрет був активним.

Для обох варіантів Aurora плани Terraform сформувалися успішно. AWS Free Plan відхилив створення Aurora MySQL та звичайного кластера Aurora PostgreSQL. На цьому тарифі дозволено лише Aurora PostgreSQL з [Express Configuration](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-free-tier.html), яку встановлений AWS Provider 6.75.0 не підтримує. Фактичне створення Aurora залежить від тарифу AWS. Локальні тести з імітацією провайдера перевіряють умовне створення кластера та writer.

Після перевірки видалено RDS, усі мережеві ресурси та групи параметрів, версії файлу стану, S3-бакет і таблицю DynamoDB. Відсутність БД, VPC, знімків і секрету підтверджено через AWS API.
