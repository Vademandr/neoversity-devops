"""Bounded read-only HTTP traffic from a Kubernetes Job inside namespace django."""
from concurrent.futures import ThreadPoolExecutor
from time import monotonic
from urllib.request import Request, urlopen

deadline = monotonic() + 90


def worker():
    successes = failures = 0
    request = Request("http://django/", headers={"Host": "localhost"})
    while monotonic() < deadline:
        try:
            with urlopen(request, timeout=3) as response:
                response.read()
                successes += 1
        except OSError:
            failures += 1
    return successes, failures


with ThreadPoolExecutor(max_workers=4) as pool:
    results = [pool.submit(worker) for _ in range(4)]
    ok, errors = map(sum, zip(*(task.result() for task in results)))
    print(f"HTTP success={ok} failed={errors}")
    if not ok or errors > ok:
        raise SystemExit(1)
