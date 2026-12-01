import http from 'k6/http';
import { check } from 'k6';

export const options = {
  scenarios: {
    load_test: {
      executor: 'ramping-arrival-rate',
      startRate: 2,
      timeUnit: '1s',
      preAllocatedVUs: 20,
      maxVUs: 50,
      stages: [
        { target: 2, duration: '30s' },
        { target: 30, duration: '30s' },
        { target: 30, duration: '2m' },
        { target: 2, duration: '30s' },
        { target: 2, duration: '30s' },
      ],
    },
  },

  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<500'],
    dropped_iterations: ['count==0'],
    checks: ['rate>0.99'],
  },
};

const BASE_URL = __ENV.BASE_URL || 'http://k3d-orders-serverlb';

export default function () {
  const response = http.get(`${BASE_URL}/work?ms=50`, {
    timeout: '5s',
  });

  check(response, {
    'status is 200': (r) => r.status === 200,
  });
}