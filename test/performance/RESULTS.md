# Accepted local stress-test result

Run: September 14, 2026 (America/Chicago).

- Stack at the time (2026-09-14): Pingap 0.14.3 (production now runs 0.15.0) → Puma 8.0.2 / Rails 8.1.3.1, PostgreSQL 18.6, Valkey 9.1.2.
- Disposable database: 2,004 facilities and 20,021 conditions.
- Rails container: **2 CPUs**, two Puma workers, five threads each, supplied only by `deploy/compose.stress.yml`.
- Load: ramp to 1,000 concurrent virtual users; 30-second hold; one-second think time; public facility, condition, category, and item lists.
- 21,990 completed requests, **zero request failures**.
- All checked responses negotiated **HTTP/2** and **gzip**.
- During the 1,000-user hold: 11,310 requests; mean 1.622 seconds; **p95 2.041 seconds**; maximum 2.298 seconds.
- The p95 threshold of two seconds narrowly failed, so k6 exited with status 99. The user explicitly accepted this result. The p99 threshold of five seconds passed.

This measures public browsing on a shared local Docker host, not 1,000 simultaneous logins or a production Droplet capacity guarantee. Subsequent authentication changes received functional and browser regression checks; this load test was not repeated for authenticated traffic.

Production Compose and `deploy/vps.sh` do not load `deploy/compose.stress.yml`; they impose no two-CPU cap or stress-specific worker/thread settings. To repeat the benchmark, explicitly add that override to the command described in [README.md](README.md).
