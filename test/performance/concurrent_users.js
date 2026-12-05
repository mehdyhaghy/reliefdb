import http from 'k6/http';
import { check, sleep } from 'k6';
import exec from 'k6/execution';
import { Rate, Trend } from 'k6/metrics';

const http2 = new Rate('http2');
const compressed = new Rate('compressed');
const peakErrors = new Rate('peak_errors');
const peakLatency = new Trend('peak_latency', true);
const users = Number(__ENV.USERS || 1000);
const routes = ['/facilities/list', '/conditions/listall', '/categories/list', '/items/list'];

export const options = {
  stages: [
    { duration: '10s', target: Math.min(100, users) },
    { duration: '10s', target: Math.min(500, users) },
    { duration: '10s', target: users },
    { duration: '30s', target: users },
    { duration: '10s', target: 0 },
  ],
  gracefulRampDown: '10s',
  thresholds: {
    http_req_failed: ['rate<0.01'],
    peak_errors: ['rate<0.01'],
    peak_latency: ['p(95)<2000', 'p(99)<5000'],
    http2: ['rate==1'],
    compressed: ['rate==1'],
  },
};

export default function () {
  const path = routes[(__VU + __ITER) % routes.length];
  const start = exec.instance.currentTestRunDuration;
  const peak = start >= 30000 && start < 60000;
  const response = http.get(`${__ENV.BASE_URL || 'https://localhost'}${path}`, {
    headers: { 'Accept-Encoding': 'gzip', Host: __ENV.HOST || 'localhost' },
    timeout: '10s',
    tags: { name: path, phase: peak ? 'peak' : 'ramp' },
  });
  const ok = check(response, {
    'page returns 200': r => r.status === 200,
    'page contains application HTML': r => r.body && r.body.includes('Relief Database'),
  });
  http2.add(response.proto === 'HTTP/2.0');
  compressed.add(response.headers['Content-Encoding'] === 'gzip');
  if (peak) {
    peakErrors.add(!ok);
    peakLatency.add(response.timings.duration);
  }
  sleep(1);
}

export function handleSummary(data) {
  return { '/results/summary.json': JSON.stringify(data, null, 2) };
}
