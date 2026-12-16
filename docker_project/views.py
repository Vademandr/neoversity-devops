from django.db import DatabaseError, connection
from django.http import HttpResponse


def home(request):
    try:
        # A real SQL query verifies that Django can communicate with PostgreSQL.
        with connection.cursor() as cursor:
            cursor.execute("SELECT 1")
            connected = cursor.fetchone() == (1,)
    except DatabaseError:
        connected = False

    if not connected:
        return HttpResponse("PostgreSQL connection failed.", status=503)

    return HttpResponse(
        """<!doctype html>
<html lang="uk">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Docker — Lesson 4</title>
  <style>
    body { font-family: system-ui, sans-serif; max-width: 720px; margin: 60px auto;
           padding: 0 24px; color: #17283e; background: #f5f8fc; }
    main { background: white; padding: 32px; border-radius: 12px; }
    li { margin: 12px 0; }
    strong { color: #16794b; }
  </style>
</head>
<body>
  <main>
    <h1>Docker — Lesson 4</h1>
    <p>Навчальний проєкт Django + PostgreSQL + Nginx</p>
    <ul>
      <li>Django: <strong>працює</strong></li>
      <li>PostgreSQL: <strong>підключення успішне</strong> (SELECT 1)</li>
    </ul>
    <p>Перевірте заголовок Server у відповіді, щоб підтвердити проксирування Nginx.</p>
  </main>
</body>
</html>"""
    )
