import { createElement } from "react";
import { createRoot } from "react-dom/client";
import { ChannelTree, type FeatureViews } from "./channel-tree";
import { type ChannelShell, createChannelStore } from "./generated/view-state";
import { benchTodoCount, measureChannel } from "./bench";
import { init } from "./swift";

/**
 * Wasm을 불러오고 앱 채널(ADR-0037)을 잇는다. `start`에 Swift 진입점을 넘긴다.
 * 스토어와 React 트리(`#app`)는 Swift보다 먼저 만들고, 액션은 Wasm을 불러온 뒤 `receiveChannelMessage`로 보낸다.
 * `shell`은 Swift가 채널로 부르는 셸 기능이다(ADR-0043).
 */
export async function startWithChannel(
  views: Partial<FeatureViews>,
  start: (exports: Awaited<ReturnType<typeof init>>["exports"], host: { send(message: string): void }) => void,
  shell: ChannelShell = {},
): Promise<void> {
  let receive: (message: string) => void = () => {
    throw new Error("RIBsChannel: Swift is not loaded yet");
  };
  const store = createChannelStore((message) => receive(message), console.error, shell);
  const container = document.getElementById("app");
  if (!container) throw new Error("RIBsChannel: #app not found");
  createRoot(container).render(createElement(ChannelTree, { store, views }));
  const { exports } = await init();
  const channel = { receive: (message: string) => exports.receiveChannelMessage(message), send: (message: string) => store.send(message) };
  const measured = benchTodoCount === undefined ? channel : measureChannel(channel.receive, channel.send);
  receive = measured.receive;
  start(exports, { send: measured.send });
}
