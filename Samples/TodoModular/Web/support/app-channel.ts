import { createChannelDispatcher, type ChannelFeatureViews } from "./generated/view-state";
import { init } from "./swift";

/**
 * Wasm을 불러오고 앱 채널(ADR-0037)을 잇는다. `start`에 Swift 진입점을 넘긴다.
 * 디스패처는 Swift보다 먼저 만들고, 액션은 Wasm을 불러온 뒤 `receiveChannelMessage`로 보낸다.
 */
export async function startWithChannel(
  views: Partial<ChannelFeatureViews>,
  start: (exports: Awaited<ReturnType<typeof init>>["exports"], host: { send(message: string): void }) => void,
): Promise<void> {
  let receive: (message: string) => void = () => {
    throw new Error("RIBsChannel: Swift is not loaded yet");
  };
  const host = createChannelDispatcher(views, (message) => receive(message));
  const { exports } = await init();
  receive = (message) => exports.receiveChannelMessage(message);
  start(exports, host);
}
