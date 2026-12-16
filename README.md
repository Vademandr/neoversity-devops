# Docker — домашнє завдання №4

Навчальний проєкт Neoversity: Django, PostgreSQL і Nginx у трьох Docker-контейнерах.

## Архітектура

```text
Browser (http://localhost:80)
          |
        nginx
          | http://django:8000 (alias сервісу web)
         web (Django)
          | db:5432
         db (PostgreSQL)
          |
      postgres_data
```

- `web`: Python 3.12, Django 5.2, psycopg; автоматично виконує міграції перед запуском.
- `db`: PostgreSQL 16 із постійним Docker volume.
- `nginx`: reverse proxy; єдиний сервіс із портом, доступним на хості.
- Healthchecks забезпечують послідовність запуску: база даних → Django → Nginx.

## Запуск

Потрібні Docker та Docker Compose. Перейдіть до кореня репозиторію (гілка `lesson-4`).

```bash
docker compose up -d --build
docker compose ps
```

Якщо встановлено команду `docker-compose`, можна використовувати її замість `docker compose`:

```bash
docker-compose up -d --build
```

Відкрийте http://localhost. Сторінка відображає успішне підключення до PostgreSQL лише після виконання реального SQL-запиту.

## Перевірка

```bash
curl -i http://localhost/
docker compose exec web python manage.py check
docker compose exec web python manage.py showmigrations
docker compose exec db psql -U django_user -d django_db -c "SELECT current_database(), version();"
docker compose logs web db nginx
```

Очікується HTTP 200 із заголовком `Server: nginx`, успішне підключення PostgreSQL і виконані міграції. Команда psql використовує стандартні навчальні значення; за наявності власного .env підставте відповідні параметри.

Зупинка: `docker compose down`. Дані PostgreSQL зберігаються у volume. Команда `docker compose down -v` також видаляє дані, тому використовуйте її лише для повного скидання.

## Налаштування

Стандартні значення середовища призначені тільки для локального навчання, тому запуск можливий без створення .env. За потреби скопіюйте .env.example до .env та задайте власні значення. PostgreSQL і Django не публікують порти на хості; Nginx доступний тільки через loopback. Django runserver використовується лише для навчального середовища, не для production.

У конфігурації використано ім’я сервісу `web` і мережевий alias `django`, щоб одночасно виконати вимоги до назви сервісу та заданого nginx.conf.
