import os

from django.http import JsonResponse


def home(request):
    return JsonResponse({"service": "django", "version": os.getenv("APP_VERSION", "local")})
