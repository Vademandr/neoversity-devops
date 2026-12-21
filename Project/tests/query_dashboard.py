import base64
import json
import math
import os
import sys
import time
from urllib.parse import urlencode
from urllib.request import Request, urlopen

django, grafana = sys.argv[1:]
auth = base64.b64encode(("admin:" + os.environ["GRAFANA_PASSWORD"]).encode()).decode()


def api(path):
    request = Request("http://" + grafana + "/api/" + path, headers={"Authorization": "Basic " + auth})
    with urlopen(request, timeout=5) as response:
        return json.load(response)


def query(expr):
    data = api("datasources/proxy/uid/prometheus/api/v1/query?" + urlencode({"query": expr}))
    return [float(row["value"][1]) for row in data["data"]["result"]]


for attempt in range(60):
    try:
        with urlopen("http://" + django + "/counter/", timeout=3) as response:
            assert json.load(response)["count"] == 0
        dashboard = api("dashboards/uid/neoversity-django")["dashboard"]
        assert dashboard["title"] == "Neoversity Django"
        results = [query(panel["targets"][0]["expr"]) for panel in dashboard["panels"]]
        # Container metrics require Kubernetes. All six queries must parse.
        if results[0] == [1] and all(any(math.isfinite(x) and x > 0 for x in series)
                                     for series in results[1:4]):
            print("Grafana → Prometheus → Django OK, first four panels:", results[:4])
            break
    except OSError as error:
        if attempt % 10 == 0:
            print("Waiting for services:", error, flush=True)
    time.sleep(2)
else:
    raise RuntimeError("No complete application metrics from Grafana within the retry limit")
