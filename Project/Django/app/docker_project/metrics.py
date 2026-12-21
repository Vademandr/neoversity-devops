from time import monotonic

from django.http import HttpResponse
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

requests = Counter("django_http_requests", "Completed HTTP requests", ["view", "status"])
duration = Histogram("django_http_duration_seconds", "HTTP response time", ["view"])


def observe(get_response):
    def middleware(request):
        started = monotonic()
        response = get_response(request)
        # Bound label cardinality and exclude Prometheus and Kubernetes probes.
        view = request.resolver_match.url_name if request.resolver_match else None
        if view in {"home", "counter"}:
            requests.labels(view, response.status_code).inc()
            duration.labels(view).observe(monotonic() - started)
        return response

    return middleware


def metrics(request):
    return HttpResponse(generate_latest(), content_type=CONTENT_TYPE_LATEST)
