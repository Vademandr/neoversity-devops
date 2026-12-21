from unittest.mock import patch

from django.db import OperationalError
from django.test import SimpleTestCase, override_settings


@override_settings(ALLOWED_HOSTS=["testserver"])
class EndpointTests(SimpleTestCase):
    @patch.dict("os.environ", {"APP_VERSION": "test-version"})
    def test_release_version(self):
        response = self.client.get("/")
        self.assertEqual(response.json(), {"service": "django", "version": "test-version"})

    @patch("docker_project.views.Counter.objects.filter", side_effect=OperationalError("private"))
    def test_unavailable_database(self, _filter):
        response = self.client.get("/counter/")
        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.json(), {"error": "database unavailable"})

    def test_reject_unsupported_methods(self):
        self.assertEqual(self.client.post("/ready/").status_code, 405)
        self.assertEqual(self.client.delete("/counter/").status_code, 405)

    @patch("docker_project.views.Counter.objects.filter", side_effect=OperationalError("private"))
    def test_metrics_and_probes(self, _filter):
        self.client.get("/")
        self.client.get("/counter/")
        self.client.get("/ready/")
        response = self.client.get("/metrics")
        self.assertEqual(response.status_code, 200)
        self.assertContains(response, 'django_http_requests_total{status="503",view="counter"}')
        self.assertContains(response, 'django_http_duration_seconds_count{view="home"}')
        self.assertNotContains(response, 'view="ready"')
        self.assertNotContains(response, 'view="metrics"')
        self.assertNotContains(response, "private")
