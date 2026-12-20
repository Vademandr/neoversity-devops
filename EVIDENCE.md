# ДЗ 7. Результати запуску в AWS

Регіон us-west-2, 19 грудня 2026 року. Статус частковий. Це стислий звіт без ідентифікаторів акаунта, мережевих адрес та конфіденційних даних.

| Критерій | Перевірений результат |
|---|---|
| Terraform і backend | Локальний план та застосування модуля s3_backend дали 5 створених, 0 змінених, 0 видалених ресурсів. Перенесено 5 записів у S3, перевірено версію об’єкта та SSE AES256. Для блокувань створено DynamoDB. |
| Мережа й EKS | Після міграції план передбачав 36 створень без змін чи видалень. Реально додано 33 ресурси, з них 18 VPC, 13 EKS та 2 ECR. NAT був available. EKS 1.36 був ACTIVE, але без груп вузлів. Перевірено STS AssumeRole для окремої ролі адміністратора. |
| ECR і Django | Зібрано Linux amd64 та опубліковано lab-v1. Digest після push збігся з DescribeImages, префікс sha256:eca5f2a04f96. |
| Helm і застосунок | Локальні lint та template перевіряють 7 об’єктів. ConfigMap через envFrom, окремий Secret, внутрішній PostgreSQL 16 і Job міграцій перевірені лише за маніфестами. Контролер, Metrics Server і застосунок у кластер не встановлювалися. Публічний Service, HTTP 200 та SELECT 1 не перевірені. |
| HPA | У маніфесті autoscaling/v2, від 2 до 6 реплік, CPU 70% за request 250m. Реальних вимірювань або подій масштабування немає. |

## Причина зупинки

Перед запуском перевірено доступність t3.medium у трьох зонах та 8 вільних стандартних vCPU. AWS відхилив CreateNodegroup для lesson-7-workers з HTTP 403 AccessDeniedException на iam:PassRole. Немає підтвердження, що причиною був тариф чи квоти. Перевірити передачу конкретної ролі lesson-7-worker за [інструкцією IAM](IAM.md). Права під час роботи не розширювалися, тариф не змінювався.

## Прибирання

Образ видалено за перевіреним digest. Після зворотної міграції перевірено 38 локальних записів і резервну копію. Terraform видалив 15 ресурсів EKS та ECR. AWS підтвердив відсутність кластера, репозиторію, EC2, балансувальників та цільових груп. Вузлів не створено. Сервісні ролі акаунта не видалялися.

Видалено 18 ресурсів мережі. Перша спроба DisassociateAddress повернула 403. Після завершення видалення NAT адреса вже не мала асоціації. Новий план видалив тільки вільний EIP через ReleaseAddress. Власник підтвердив видалення версій ключа стану. Останній план видалив 5 ресурсів backend. Підсумок terraform state list — 0 ресурсів.

Контроль API після видалення підтвердив відсутність EKS, ECR, NLB, target groups, EC2, дисків з тегами кластера, ENI, NAT, EIP, VPC, підмереж, таблиць маршрутів, IGW, S3, DynamoDB і чотирьох ролей Terraform. Terraform завершив видалення OIDC, але окрема перевірка GetOpenIDConnectProvider повернула AccessDenied. Власнику варто звірити IAM → Identity providers, нічого не видаляти за одним лише регіоном. Власні ролі та політики, створені власником, залишилися під його контролем.

Від початку застосування до порожнього стану минуло близько 25 хвилин. Фактичні витрати не підтверджено. Дані Billing можуть оновлюватися із затримкою. Тариф не змінювався.


## Повторний запуск після виправлення IAM

- Власник підтвердив Free Plan та достатність кредитів. В AWS доступно 8 vCPU, EKS та ECR спочатку відсутні.
- Bootstrap: 5 створено, S3 SSE та version підтверджені. Новий план 36 створень. Образ lab-v1 опубліковано, digest перевірено.
- CreateNodegroup пройшов перевірку PassRole, але повернув InvalidRequestException через недостатнє iam:GetRole для SLR AWSServiceRoleForAmazonEKSNodegroup. Власник надав точковий дозвіл; наступний план мав 3 створення та 0 змін/видалень.
- Група lesson-7-workers перейшла у CREATING, але понад 30 хвилин EC2 не з’явилися, health issues порожній. Застосування коректно перервано для прибирання. Причину затримки не встановлено.
- 39 записів збережено, образ видалено, стан мігровано локально. Terraform видалив 16 записів EKS/ECR. API підтвердив відсутність EKS, ECR, EC2, EBS, NLB, TG і ENI кластера. Helm, PostgreSQL, ConfigMap, HTTP та HPA у живому кластері не перевірені.
- Мережа (18 ресурсів) і backend (5 ресурсів) видалені. Після 403 DisassociateAddress підтвердили, що NAT вже deleted і EIP відв’язаний. Після BucketNotEmpty власник очистив останню версію ключа, бакет видалено.
- Підсумок state list — 0. API підтвердив відсутність EKS/ECR, EBS, EC2, NLB/TG, VPC, NAT, EIP, ENI, підмереж, маршрутів, IGW, S3, DynamoDB і чотирьох ролей Terraform. OIDC окремо перевірити власнику (AccessDenied на читання). Від старту до порожнього стану близько 77 хвилин. Фактичні витрати не підтверджено.


## Третій запуск після діагностики CloudTrail

CloudTrail підтвердив Client.InvalidParameterCombination для RunInstances від Auto Scaling: The specified instance type is not eligible for Free Tier. Тип t3.medium. Замінено на m7i-flex.large, AWS DescribeInstanceTypes повернув FreeTierEligible=true. Вартість одного вузла за регіональним прайс-листом Oregon приблизно 0,09576 USD/год. Бюджет 5 USD кредитів.

| Критерій | Результат |
|---|---|
| Terraform backend та VPC | 5 ресурсів backend і 36 основних ресурсів створено, S3 SSE та version підтверджено. |
| EKS 1.36 | ACTIVE, managed node group ACTIVE, 2 × m7i-flex.large running, 2/2 Kubernetes Ready, по 29 allocatable pods. |
| ECR | Образ lab-v1 завантажено, digest збігся, префікс sha256:eca5f2a04f96. |
| Helm і застосунок | Реліз deployed, PostgreSQL 1/1, Django 2/2, Job міграції Succeeded. ConfigMap і Secret підключені через envFrom. HTTP 200 та SELECT 1 підтверджені через локальний port-forward. |
| LoadBalancer | Контролер 3.6.3 Ready, Service LoadBalancer створено. AWS відхилив CreateLoadBalancer (400 OperationNotPermitted: This AWS account currently does not support creating load balancers). Публічна адреса відсутня. |
| HPA | Metrics Server Ready, метрики доступні. Ціль 70%, 2–6 реплік. Початкове навантаження 38%, посилене навантаження дало 122% та 154% CPU, actual replicas 4, desired 4. Спостереження після тесту припинено під час прибирання, повернення до 2 не підтверджено. |

Застосунок, Metrics Server та контролер видалено, NLB/TG 0. Образ видалено, усі 41 записи перенесені у локальний state перед видаленням інфраструктури.

Прибирання завершено за приблизно 45 хвилин від початку застосування. Terraform state list порожній, 41 ресурс видалено. API підтвердив відсутність EKS, ECR, обох EC2 та їхніх двох EBS, NLB/TG, ENI, NAT, EIP, VPC, підмереж, таблиць маршрутів, IGW, S3, DynamoDB та чотирьох ролей Terraform. OIDC видалено Terraform, незалежне читання GetOpenIDConnectProvider повернуло AccessDenied. Власник підтвердив видалення політики lesson-7-lbc. Фактичні витрати в Billing ще не підтверджено. Тариф не змінювався.
