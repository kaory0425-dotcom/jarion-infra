// 조회 부하 시험: 초당 요청 수를 단계적으로 올리며 어디서 느려지는지 찾는다.
// 도착률(arrival rate) 방식이라 서버가 느려져도 요청은 계획대로 계속 들어간다.
// 실행: k6 run -e BASE_URL=http://192.168.50.10 -e PEAK=500 tests/read-ramp.js
import http from 'k6/http';
import { check } from 'k6';
import { Rate } from 'k6/metrics';

const BASE = __ENV.BASE_URL || 'http://192.168.50.10';
const PEAK = parseInt(__ENV.PEAK || '500', 10);
const STEP = __ENV.STEP || '60s';

const errors = new Rate('errors');

export const options = {
  discardResponseBodies: true,
  scenarios: {
    read: {
      executor: 'ramping-arrival-rate',
      startRate: Math.round(PEAK * 0.1),
      timeUnit: '1s',
      preAllocatedVUs: 200,
      maxVUs: 2000,
      stages: [
        { target: Math.round(PEAK * 0.2), duration: STEP },
        { target: Math.round(PEAK * 0.4), duration: STEP },
        { target: Math.round(PEAK * 0.6), duration: STEP },
        { target: Math.round(PEAK * 0.8), duration: STEP },
        { target: PEAK, duration: STEP },
        { target: PEAK, duration: STEP },
      ],
    },
  },
  thresholds: {
    http_req_duration: ['p(95)<300'],
    errors: ['rate<0.01'],
    dropped_iterations: ['count<100'],
  },
};

export default function () {
  // 목록 70%, 단건 30%
  const url = Math.random() < 0.7 ? `${BASE}/api/events` : `${BASE}/api/events/${1 + Math.floor(Math.random() * 3)}`;
  const res = http.get(url, { tags: { name: 'read' } });
  const ok = check(res, { 'status 200': (r) => r.status === 200 });
  errors.add(!ok);
}
