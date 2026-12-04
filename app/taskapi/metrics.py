"""Prometheus metrics for the Task API (Phase 7).

Prometheus PULLS: every 30 s it calls GET /metrics and stores the numbers it reads there.
This module creates those numbers and serves them.

The three questions every HTTP service must answer ("RED" method):
    Rate      how many requests per second?        → http_requests_total (counter)
    Errors    how many of them failed (5xx)?        → same counter, label status="5xx"
    Duration  how long did they take?               → http_request_duration_seconds (histogram)

Why /metrics on its OWN port (9000) and not next to /tasks on 8000?
The Gateway (HTTPRoute) only forwards to port 8000, so the metrics are reachable from
inside the cluster (Prometheus) but never from the internet. Metrics leak a lot
(routes, traffic volumes, versions) and nobody outside needs them.

Explained in docs/07-monitoring.md, Step 7.2.
"""

import time

from fastapi import Request
from prometheus_client import Counter, Histogram, Info, start_http_server

# Label "route" is the route TEMPLATE ("/tasks/{task_id}"), never the real path
# ("/tasks/17"). Every distinct label value is a separate time series in Prometheus:
# real paths would create one series per task id, forever ("cardinality explosion").
REQUESTS = Counter(
    "http_requests_total",
    "HTTP requests handled, by method, route template and status code.",
    ["method", "route", "status"],
)

# A histogram counts requests per duration "bucket" (≤5 ms, ≤10 ms, … ≤5 s). Prometheus
# can then compute percentiles (p95 = "95% of requests were faster than this") over any
# time window, summed over all pods: histogram_quantile(0.95, …).
LATENCY = Histogram(
    "http_request_duration_seconds",
    "Time spent handling HTTP requests, by method and route template.",
    ["method", "route"],
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0),
)

# Exposed as taskapi_build_info{version="sha-…"} 1: lets a dashboard show which version
# each pod runs, and lets you line up "errors started" with "new version deployed".
BUILD = Info("taskapi_build", "Version of the running Task API.")


def route_of(request: Request) -> str:
    """The matched route template, or 'unmatched' (404 for an unknown path)."""
    route = request.scope.get("route")
    return getattr(route, "path", "unmatched")


async def record_request(request: Request, call_next):
    """HTTP middleware: time every request and count it with its outcome.

    status starts at 500: if the endpoint raises an exception (e.g. the database is
    down), call_next re-raises it and Starlette answers 500. It still gets counted.
    """
    start = time.perf_counter()
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
        return response
    finally:
        route = route_of(request)
        REQUESTS.labels(request.method, route, str(status)).inc()
        LATENCY.labels(request.method, route).observe(time.perf_counter() - start)


def start_metrics_server(port: int, version: str) -> None:
    """Serve /metrics on its own port, in a background thread. port=0 → disabled."""
    BUILD.info({"version": version})
    if port:
        start_http_server(port)
