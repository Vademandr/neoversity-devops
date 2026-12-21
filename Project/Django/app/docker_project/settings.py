import os
import secrets

# No sessions or signed data are shared between these stateless workers.
SECRET_KEY = secrets.token_urlsafe(64)
DEBUG = False
ALLOWED_HOSTS = os.getenv("DJANGO_ALLOWED_HOSTS", "localhost,127.0.0.1").split(",")
if os.getenv("POD_IP"):
    ALLOWED_HOSTS.append(os.environ["POD_IP"])
MIDDLEWARE = [
    "docker_project.metrics.observe",
    "django.middleware.security.SecurityMiddleware",
    "django.middleware.common.CommonMiddleware",
]
ROOT_URLCONF = "docker_project.urls"
WSGI_APPLICATION = "docker_project.wsgi.application"

INSTALLED_APPS = ["docker_project"]
DATABASES = {
    "default": {
        "ENGINE": "django.db.backends.postgresql",
        "HOST": os.environ["DB_HOST"],
        "PORT": os.getenv("DB_PORT", "5432"),
        "NAME": os.getenv("DB_NAME", "django"),
        "USER": os.getenv("DB_USER", "django_app"),
        "PASSWORD": os.environ["DB_PASSWORD"],
        "OPTIONS": {
            "sslmode": os.getenv("DB_SSLMODE", "require"),
            "connect_timeout": 3,
        },
    }
}
