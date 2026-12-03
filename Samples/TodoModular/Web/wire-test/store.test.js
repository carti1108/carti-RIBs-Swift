// 생성 스토어(#46)를 테스트용 계약의 TS 생성물(`Tests/BridgeGenFixtures/Snapshots/view-state.ts`)로 직접 돌린다.
// node의 타입 제거 실행(--experimental-strip-types)으로 .ts를 그대로 불러온다.
import assert from "node:assert/strict";
import { test } from "node:test";
import { createChannelStore } from "../../../../Tests/BridgeGenFixtures/Snapshots/view-state.ts";

const message = (op, fields) => JSON.stringify({ v: 1, op, ...fields });

test("맨위화면이mount되고render되면_roots와상태를담고액션을돌려주는지", () => {
  // given
  const received = [];
  const store = createChannelStore((m) => received.push(JSON.parse(m)));

  // when
  store.send(message("mount", { screenId: "1", feature: "Sample" }));
  const beforeRender = store.screen("1").state;
  store.send(message("render", { screenId: "1", state: { title: "a" } }));
  store.screen("1").dispatch({ kind: "refresh" });

  // then
  assert.equal(beforeRender, null);
  assert.deepEqual(store.roots(), ["1"]);
  assert.deepEqual(store.screen("1").state, { title: "a" });
  assert.deepEqual(received, [{ v: 1, op: "action", screenId: "1", action: { kind: "refresh" } }]);
});

test("부모가있을때_자식이슬롯에mount되면_부모slots에자식id를담고roots에넣지않는지", () => {
  // given
  const store = createChannelStore(() => {});
  store.send(message("mount", { screenId: "1", feature: "Sample" }));

  // when
  store.send(message("mount", { screenId: "2", feature: "Sample", parentId: "1", slot: "aside" }));

  // then
  assert.deepEqual(store.screen("1").slots, { aside: "2" });
  assert.deepEqual(store.roots(), ["1"]);
});

test("자식이있는부모가있을때_자식이unmount되면_부모슬롯만비우는지", () => {
  // given
  const store = createChannelStore(() => {});
  store.send(message("mount", { screenId: "1", feature: "Sample" }));
  store.send(message("mount", { screenId: "2", feature: "Sample", parentId: "1", slot: "main" }));
  const parentBefore = store.screen("1");

  // when
  store.send(message("unmount", { screenId: "2" }));

  // then
  assert.deepEqual(store.screen("1").slots, {});
  assert.notEqual(store.screen("1"), parentBefore);
  assert.equal(store.screen("2"), undefined);
});

test("자식이있는부모가있을때_부모가unmount되면_자식도지우고roots에서빼는지", () => {
  // given
  const store = createChannelStore(() => {});
  store.send(message("mount", { screenId: "1", feature: "Sample" }));
  store.send(message("mount", { screenId: "2", feature: "Sample", parentId: "1", slot: "main" }));

  // when
  store.send(message("unmount", { screenId: "1" }));

  // then
  assert.deepEqual(store.roots(), []);
  assert.equal(store.screen("2"), undefined);
});

test("선언하지않은슬롯으로mount하면_오류로알리고반영하지않는지", () => {
  // given
  const errors = [];
  const store = createChannelStore(() => {}, (m) => errors.push(m));
  store.send(message("mount", { screenId: "1", feature: "Sample" }));

  // when
  store.send(message("mount", { screenId: "2", feature: "Sample", parentId: "1", slot: "side" }));

  // then
  assert.deepEqual(errors, ["RIBsChannel: no slot side in 1"]);
  assert.equal(store.screen("2"), undefined);
});

test("구독중일때_메시지를반영하면_반영한뒤에알리고내려간화면의render는알리지않는지", () => {
  // given
  const store = createChannelStore(() => {});
  const seen = [];
  store.subscribe(() => seen.push(store.screen("1")?.state ?? null));

  // when
  store.send(message("mount", { screenId: "1", feature: "Sample" }));
  store.send(message("render", { screenId: "1", state: { title: "a" } }));
  store.send(message("unmount", { screenId: "1" }));
  store.send(message("render", { screenId: "1", state: { title: "b" } }));

  // then
  assert.deepEqual(seen, [null, { title: "a" }, null]);
});

// 셸 기능 요청(#45, ADR-0043)
const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

test("셸기능처리가있을때_request가오면_인자를넘기고결과를response로돌려주는지", async () => {
  // given
  const received = [];
  const calls = [];
  const shell = {
    SampleStorage: {
      save: async (tag, key) => {
        calls.push([tag, key]);
        return { kind: "success" };
      },
      load: async () => ({ kind: "failure", error: { kind: "denied" } }),
    },
  };
  const store = createChannelStore((m) => received.push(JSON.parse(m)), () => {}, shell);
  let notified = 0;
  store.subscribe(() => notified++);

  // when
  store.send(message("request", { requestId: "r1", port: "SampleStorage", method: "save", args: { tag: { name: "swift", color: 3 }, key: "pin" } }));
  store.send(message("request", { requestId: "r2", port: "SampleStorage", method: "load", args: { key: "pin" } }));
  await flush();

  // then
  assert.deepEqual(calls, [[{ name: "swift", color: 3 }, "pin"]]);
  assert.deepEqual(received, [
    { v: 1, op: "response", requestId: "r1", result: { kind: "success" } },
    { v: 1, op: "response", requestId: "r2", result: { kind: "failure", error: { kind: "denied" } } },
  ]);
  assert.equal(notified, 0);
});

test("처리할곳이없거나처리가실패할때_request가오면_transport로답하는지", async () => {
  // given
  const received = [];
  const shell = {
    SampleStorage: {
      count: () => {
        throw new Error("boom");
      },
      load: async () => {
        throw new Error("offline");
      },
    },
  };
  const store = createChannelStore((m) => received.push(JSON.parse(m)), () => {}, shell);
  const bare = createChannelStore((m) => received.push(JSON.parse(m)));

  // when
  store.send(message("request", { requestId: "r1", port: "SampleStorage", method: "count", args: {} }));
  store.send(message("request", { requestId: "r2", port: "SampleStorage", method: "load", args: { key: "pin" } }));
  store.send(message("request", { requestId: "r3", port: "SampleStorage", method: "nope", args: {} }));
  bare.send(message("request", { requestId: "r4", port: "SampleStorage", method: "count", args: {} }));
  await flush();

  // then
  assert.deepEqual(
    received.map((m) => [m.requestId, m.result.kind]).sort(),
    [["r1", "transport"], ["r2", "transport"], ["r3", "transport"], ["r4", "transport"]],
  );
  assert.match(received.find((m) => m.requestId === "r1").result.message, /boom/);
});
