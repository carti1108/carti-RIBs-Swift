// `Fixtures/wire`(#43)가 TS 생성물의 가정과 맞는지 본다. TS 생성물은 타입 선언뿐이라 JSON.parse 결과를 그대로 쓴다.
// Swift(`Tests/BridgeGenRoundTripTests`)·Kotlin(`Android/bridge/src/test`)과 같은 파일을 쓴다.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

const root = new URL("../../../../Fixtures/wire/", import.meta.url);
const read = (path) => JSON.parse(readFileSync(new URL(path, root), "utf8"));

test("상태픽스처일때_파싱후다시쓰면_원본과같은지", () => {
  // given
  const fixture = read("values/SampleViewState.json");

  // when
  const reencoded = JSON.parse(JSON.stringify(fixture));

  // then
  assert.deepEqual(reencoded, fixture);
});

test("상태픽스처일때_wire타입을보면_TS생성물의타입과맞는지", () => {
  // given
  const state = read("values/SampleViewState.json");

  // when / then
  // Int64·UInt64·Decimal은 문자열(브랜드 문자열·string), Date는 epoch 밀리초 number다.
  for (const key of ["big", "huge", "amount"]) assert.equal(typeof state[key], "string", key);
  assert.equal(typeof state.createdAt, "number");
  // String raw 값 enum 키는 객체, 그 밖의 키는 { key, value } 배열이다.
  assert.equal(Array.isArray(state.byChannel), false);
  for (const key of ["byId", "byPriority"]) {
    assert.ok(state[key].every((entry) => Object.keys(entry).sort().join() === "key,value"), key);
  }
  assert.ok(state.byId.every((entry) => typeof entry.key === "string"));
});

test("액션픽스처일때_모든case가kind를갖는지", () => {
  // given
  const actions = read("values/SampleViewAction.json");

  // when / then
  assert.ok(actions.every((action) => typeof action.kind === "string"));
});

for (const op of ["mount", "render", "unmount", "request", "action", "response"]) {
  test(`envelope픽스처일때_읽으면_버전1과op가${op}인지`, () => {
    // given / when
    const message = read(`envelopes/${op}.json`);

    // then
    assert.equal(message.v, 1);
    assert.equal(message.op, op);
  });
}
