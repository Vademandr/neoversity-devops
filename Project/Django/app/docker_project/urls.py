from django.urls import path
from django.views.decorators.http import require_safe

from .metrics import metrics
from .views import counter, home

urlpatterns = [
    path("metrics", metrics, name="metrics"),
    path("ready/", require_safe(counter), name="ready"),
    path("", home, name="home"),
    path("counter/", counter, name="counter"),
]
