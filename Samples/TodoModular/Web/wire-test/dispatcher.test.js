// 생성 디스패처(#44)를 테스트용 계약의 TS 생성물(`Tests/BridgeGenFixtures/Snapshots/view-state.ts`)로 직접 돌린다.
// node의 타입 제거 실행(--experimental-strip-types)으로 .ts를 그대로 불러온다.
import assert from "node:assert/strict";
import { test } from "node:test";
import { createChannelDispatcher } from "../../../../Tests/BridgeGenFixtures/Snapshots/view-state.ts";

function recordingView() {
  const log = [];
  const dispatchers = new Map();
  return {
    log,
    dispatchers,
    mount: (id, dispatch) => { log.push(`mount ${id}`); dispatchers.set(id, dispatch); },
    render: (id, state) => log.push(`render ${id} ${state.title}`),
    unmount: (id) => log.push(`unmount ${id}`),
  };
}

const message = (op, fields) => JSON.stringify({ v: 1, op, ...fields });

test("메시지가순서대로오면_피처뷰에같은순서로전달하고액션을돌려주는지", () => {
  // given
  const view = recordingView();
  const received = [];
  const dispatcher = createChannelDispatcher({ Sample: view }, (m) => received.push(JSON.parse(m)));

  // when
  dispatcher.send(message("mount", { screenId: "1", feature: "Sample" }));
  dispatcher.send(message("render", { screenId: "1", state: { title: "a" } }));
  view.dispatchers.get("1")({ kind: "refresh" });
  dispatcher.send(message("unmount", { screenId: "1" }));

  // then
  assert.deepEqual(view.log, ["mount 1", "render 1 a", "unmount 1"]);
  assert.deepEqual(received, [{ v: 1, op: "action", screenId: "1", action: { kind: "refresh" } }]);
});

test("내려간화면으로render가오면_뷰에전달하지않는지", () => {
  // given
  const view = recordingView();
  const dispatcher = createChannelDispatcher({ Sample: view }, () => {});
  dispatcher.send(message("mount", { screenId: "1", feature: "Sample" }));
  dispatcher.send(message("unmount", { screenId: "1" }));

  // when
  dispatcher.send(message("render", { screenId: "1", state: { title: "a" } }));

  // then
  assert.deepEqual(view.log, ["mount 1", "unmount 1"]);
});

test("뷰가없는피처를mount하면_오류로알리는지", () => {
  // given
  const errors = [];
  const dispatcher = createChannelDispatcher({}, () => {}, (m) => errors.push(m));

  // when
  dispatcher.send(message("mount", { screenId: "1", feature: "Sample" }));

  // then
  assert.deepEqual(errors, ["RIBsChannel: no view for Sample"]);
});
