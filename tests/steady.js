// 일정 부하 시험: 초당 RATE건을 DURATION 동안 꾸준히 보낸다.
// 장애 주입(S1), 페일오버 측정, SLO 계산의 배경 부하로 쓴다.
// 실행: k6 run -e BASE_URL=http://192.168.50.10 -e RATE=50 -e DURATION=5m tests/steady.js
// TARGET 으로 경로를 바꾼다. 캐시를 거치지 않는 경로(/)로 보내면 앱 장애가 그대로 드러난다.
import http from 'k6/http';
import { check } from 'k6';
import { Rate } from 'k6/metrics';

const BASE = __ENV.BASE_URL || 'http://192.168.50.10';
const RATE = parseInt(__ENV.RATE || '50', 10);
const DURATION = __ENV.DURATION || '5m';
const TARGET = __ENV.TARGET || '/api/events';

const errors = new Rate('errors');

export const options = {
  discardResponseBodies: true,
  scenarios: {
    steady: {
      executor: 'constant-arrival-rate',
      rate: RATE,
      timeUnit: '1s',
      duration: DURATION,
      preAllocatedVUs: 100,
      maxVUs: 1000,
    },
  },
  thresholds: {
    errors: ['rate<0.001'], // SLO 99.9%
    http_req_duration: ['p(95)<300'],
  },
};

export default function () {
  const res = http.get(`${BASE}${TARGET}`, { timeout: '5s', tags: { name: 'read' } });
  const ok = check(res, { 'status 200': (r) => r.status === 200 });
  errors.add(!ok);
}
