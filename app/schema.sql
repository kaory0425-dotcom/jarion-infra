-- 자리온 스키마. 여러 번 실행해도 같은 결과가 되도록 작성했다.
CREATE TABLE IF NOT EXISTS events (
    id        integer PRIMARY KEY,
    title     text        NOT NULL,
    capacity  integer     NOT NULL CHECK (capacity >= 0),
    remaining integer     NOT NULL CHECK (remaining >= 0),
    opens_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS reservations (
    id         bigserial PRIMARY KEY,
    event_id   integer     NOT NULL REFERENCES events (id),
    user_id    text        NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (event_id, user_id)
);

-- 테스트용 행사. 실제 행사나 실제 사람 정보가 아니다.
INSERT INTO events (id, title, capacity, remaining) VALUES
    (1, '가을 축제 푸드트럭 시식권', 500, 500),
    (2, '취업 특강 좌석', 200, 200),
    (3, '동아리 연합 설명회', 1000, 1000)
ON CONFLICT (id) DO NOTHING;
