// 오픈 시각 시험: 예약이 열리는 순간 조회와 예약이 한꺼번에 몰리는 상황.
// 조회는 READ_RATE, 예약은 WRITE_RATE로 동시에 들어간다.
// 좌석(행사 1번, 500석)보다 훨씬 많은 예약 시도를 넣어 초과 예약이 없는지 본다.
// 실행: k6 run -e BASE_URL=http://192.168.50.10 tests/open-rush.js
// 실행 전 데이터 초기화: db 노드에서 sudo jarion-reset
import http from 'k6/http';
import { check } from 'k6';
import { Counter, Rate } from 'k6/metrics';
import exec from 'k6/execution';

const BASE = __ENV.BASE_URL || 'http://192.168.50.10';
const READ_RATE = parseInt(__ENV.READ_RATE || '300', 10);
const WRITE_RATE = parseInt(__ENV.WRITE_RATE || '50', 10);
const HOLD = __ENV.HOLD || '60s';
const EVENT_ID = __ENV.EVENT_ID || '1';

const reserved = new Counter('reserved_ok');
const soldOut = new Counter('reserved_sold_out');
const limited = new Counter('rate_limited');
const errors = new Rate('errors');

export const options = {
  scenarios: {
    read: {
      executor: 'ramping-arrival-rate',
      exec: 'read',
      startRate: 10,
      timeUnit: '1s',
      preAllocatedVUs: 200,
      maxVUs: 1500,
      stages: [
        { target: READ_RATE, duration: '10s' }, // 10초 만에 피크로
        { target: READ_RATE, duration: HOLD },
        { target: 10, duration: '10s' },
      ],
    },
    write: {
      executor: 'ramping-arrival-rate',
      exec: 'write',
      startRate: 1,
      timeUnit: '1s',
      preAllocatedVUs: 100,
      maxVUs: 500,
      stages: [
        { target: WRITE_RATE, duration: '10s' },
        { target: WRITE_RATE, duration: HOLD },
        { target: 1, duration: '10s' },
      ],
    },
  },
  thresholds: {
    'http_req_duration{name:read}': ['p(95)<300'],
    'http_req_duration{name:reserve}': ['p(95)<500'],
    errors: ['rate<0.01'],
  },
};

export function read() {
  const res = http.get(`${BASE}/api/events/${EVENT_ID}`, { tags: { name: 'read' } });
  const ok = check(res, { '조회 200': (r) => r.status === 200 });
  errors.add(!ok);
}

export function write() {
  // 가짜 사용자 ID. 실행마다 겹치지 않도록 시나리오 반복 번호를 쓴다.
  const user = `u${String(exec.scenario.iterationInTest).padStart(6, '0')}`;
  const res = http.post(`${BASE}/api/events/${EVENT_ID}/reserve`, JSON.stringify({ user_id: user }), {
    headers: { 'Content-Type': 'application/json' },
    tags: { name: 'reserve' },
  });
  // 201 예약 성공, 409 매진·중복, 429 요청 제한은 모두 설계된 응답이다. 5xx만 오류로 센다.
  if (res.status === 201) reserved.add(1);
  else if (res.status === 409) soldOut.add(1);
  else if (res.status === 429) limited.add(1);
  const ok = check(res, { '예약 응답 정상(201/409/429)': (r) => [201, 409, 429].includes(r.status) });
  errors.add(!ok);
}
