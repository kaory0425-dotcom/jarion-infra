// 스모크 테스트: 배포 직후 모든 엔드포인트가 기대한 대로 응답하는지 확인한다.
// 실행: k6 run -e BASE_URL=http://192.168.50.10 tests/smoke.js
import http from 'k6/http';
import { check } from 'k6';

const BASE = __ENV.BASE_URL || 'http://192.168.50.10';

export const options = {
  vus: 1,
  iterations: 1,
  thresholds: { checks: ['rate==1.0'] },
};

export default function () {
  const list = http.get(`${BASE}/api/events`);
  check(list, {
    '목록 200': (r) => r.status === 200,
    '행사 3건': (r) => r.json('events').length === 3,
  });

  const one = http.get(`${BASE}/api/events/3`);
  check(one, { '단건 200': (r) => r.status === 200 });

  const user = `smoke${Date.now()}`;
  const headers = { 'Content-Type': 'application/json' };
  const first = http.post(`${BASE}/api/events/3/reserve`, JSON.stringify({ user_id: user }), { headers });
  check(first, { '예약 201': (r) => r.status === 201 });

  const again = http.post(`${BASE}/api/events/3/reserve`, JSON.stringify({ user_id: user }), { headers });
  check(again, { '중복 예약 409': (r) => r.status === 409 });

  const bad = http.post(`${BASE}/api/events/3/reserve`, JSON.stringify({ user_id: 'bad id!' }), { headers });
  check(bad, { '잘못된 ID 400': (r) => r.status === 400 });

  const health = http.get(`${BASE}/healthz`);
  check(health, { 'healthz 200': (r) => r.status === 200 });
}
