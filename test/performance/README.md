# Two-core concurrency test

This is an HTTP workload against rendered Rails HTML through Pingap. It uses four public pages in equal proportions, one request per virtual-user iteration, and one second of think time. It does not execute JavaScript, fetch third-party assets, log in, or simulate writes. Playwright handles separate rendered-page checks.

The default stages ramp to 100 users in 10 seconds, 500 in the next 10, and 1,000 in the next 10; hold 1,000 for 30 seconds; then ramp down over 10 seconds. Peak latency measures requests started during the 30-second hold. Default acceptance targets are less than 1% failures, peak p95 under 2 seconds, and peak p99 under 5 seconds. These are initial test targets, not a production SLA.

## Run on a disposable deployment

1. Prepare a **separate** production-like stack with a database whose name ends in `_stress`. Never point the seeder at a real deployment.
2. Include `deploy/compose.stress.yml` after the production Compose file. It caps the **web container only** at 2 CPUs and configures two Puma workers with five threads each. The database pool follows `RAILS_MAX_THREADS` per worker. Pingap, PostgreSQL, Valkey and the generator use additional resources.
3. In that stack, run `ALLOW_STRESS_SEED=1 bin/rails runner test/performance/seed.rb` once. It adds 2,000 facilities and 20,000 needs to the normal demo dataset and analyzes the database.
4. Run Grafana k6 2.2.0 on the same Docker network, with `BASE_URL=https://pingap`, `USERS=1000`, the script mounted at `/scripts`, and a writable `/results` directory:

```sh
docker run --rm --cpus=1 --network YOUR_TEST_NETWORK \
  -e BASE_URL=https://pingap -e USERS=1000 \
  -v "$PWD/test/performance:/scripts:ro" \
  -v "$PWD/tmp/stress-results:/results" \
  grafana/k6:2.2.0 run /scripts/concurrent_users.js
```

Provide a trusted certificate or, for an isolated self-signed test only, add `--insecure-skip-tls-verify` after `run`. The test verifies HTTP/2 negotiation and gzip response encoding, rather than inferring them from configuration. `summary.json` contains results and threshold outcomes. A nonzero exit status signals a failed threshold or execution error.

The seed script adds data on every run. Recreate the disposable test database before repeating the seed. Benchmark results depend on data distribution, request mix, think time, hardware and shared-host contention. Repeat on the intended Droplet before making a production capacity claim.

## Indexes

`20260915000000_add_query_indexes.rb` adds 16 secondary indexes covering observed association joins, ordered facility/condition lists, account lookup and history queries. Existing `conditions.item_id` and `shelters_users.shelter_id` indexes are retained. The migration does not impose uniqueness on legacy data. PostgreSQL builds them concurrently outside a transaction.

Check `pg_index.indisvalid` after deployment. A failed concurrent build may leave an invalid index; inspect and remove only that invalid index before retrying. Use `EXPLAIN (ANALYZE, BUFFERS)` with representative data to verify planner choices. Additional indexes should follow measured queries, since each index adds storage and write overhead.
