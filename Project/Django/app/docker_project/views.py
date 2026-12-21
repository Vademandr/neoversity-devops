import os

from django.db import DatabaseError, transaction
from django.http import JsonResponse
from django.views.decorators.http import require_http_methods

from .models import Counter


def home(request):
    return JsonResponse({"service": "django", "version": os.getenv("APP_VERSION", "local")})


@require_http_methods(["GET", "POST"])
def counter(request):
    try:
        if request.method == "POST":
            with transaction.atomic():
                row, _ = Counter.objects.select_for_update().get_or_create(name="demo")
                row.value += 1
                row.save(update_fields=["value"])
        else:
            row = Counter.objects.filter(name="demo").first()
        return JsonResponse({"count": row.value if row else 0})
    except DatabaseError:
        return JsonResponse({"error": "database unavailable"}, status=503)
