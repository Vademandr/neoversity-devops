> Історичні результати уроку 8–9. Перевірки модуля БД описано в README.md.

# ДЗ 8–9. Перевірка CI/CD в AWS

20 грудня 2026 року, регіон us-west-2.

| Етап | Результат |
|---|---|
| Terraform backend | 5 ресурсів S3/DynamoDB створено. |
| Terraform інфраструктура | 40 ресурсів створено. EKS 1.36.7, два вузли m7i-flex.large у стані Ready. |
| Helm через Terraform | 4 релізи створено. Jenkins 2/2, Argo CD 5 робочих Pod Ready, init Job Completed, PVC Jenkins 10 GiB Bound. |
| Jenkins | Job django-ci, збірка №1, результат SUCCESS. Отримано Jenkinsfile з гілки lesson-8-9, Kubernetes Agent 3/3 Running. |
| Kaniko / ECR | Образ 43885cdd7bdf-1 опубліковано з використанням IRSA. Digest sha256:ba63580e876f2c8face101173e1503e492017bc63010b8a524ee84e35602f917. |
| GitOps | Jenkins оновив values.yaml і виконав push у main (коміт e4ac132f1480da78c56572140433bc24c3216285). |
| Argo CD | Автоматично виявлено нову ревізію Git. Без ручної синхронізації отримано Synced / Healthy. |
| Django | Deployment успішно розгорнуто, 2/2 Pod Running, digest обох контейнерів збігається з ECR. HTTP 200 через port-forward, відповідь `{"service":"django","version":"43885cdd7bdf-1"}`. |

Під час запуску AWS-власник надав тимчасові права через CloudFormation. У локальній копії Terraform inline-політику builder замінено на attachment до попередньо створеної політики входу в ECR. Ця зміна обмежила потребу у правах IAM під час запуску. Опублікований Jenkinsfile виконано без змін.

## Прибирання

Jenkins job вимкнено. Application видалено (1 ресурс); три інші Helm-релізи видалено. PersistentVolume відсутні. Образ ECR видалено, AWS повернув 1 видалений образ та 0 помилок. Terraform видалив 39 ресурсів інфраструктури. Перша спроба від’єднання EIP повернула 403; після видалення NAT адреса вже була вільною, повторний план видалив 1 ресурс. Обидва стани платформи та інфраструктури порожні. Видалено 16 версій двох ключів стану, потім 5 ресурсів backend. Стан bootstrap порожній.

Незалежні запити AWS API підтвердили відсутність EKS, ECR, активних EC2, EBS Jenkins і EBS з тегом кластера, VPC, NAT, EIP, ENI, S3, DynamoDB і п’яти ролей IAM. OIDC видалено за журналом Terraform. Фактичні витрати в Billing не перевірялися. Власнику слід видалити тимчасовий стек IAM lesson-8-9-access і відкликати GitHub token.
