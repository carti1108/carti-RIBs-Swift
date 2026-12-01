import type { ReactNode } from "react";
import { createRoot, type Root } from "react-dom/client";
import type { ChannelHostBridge } from "./swift";

/** 채널 위에서 피처 하나를 그리는 법. `feature`는 Swift 피처 이름(`mount` 메시지의 `feature`)이다. */
export type ChannelFeature<State, Action> = {
  feature: string;
  draw(state: State, dispatch: (action: Action) => void): ReactNode;
};

// 코어 → 호스트 메시지. 형식은 docs/wire-format.md가 원본이다.
type CoreMessage =
  | { v: 1; op: "mount"; screenId: string; feature: string; parentId?: string | null; slot?: string | null }
  | { v: 1; op: "render"; screenId: string; state: unknown }
  | { v: 1; op: "unmount"; screenId: string }
  | { v: 1; op: "request"; requestId: string; port: string; method: string; args: unknown };

type MountedScreen = { root: Root; feature: ChannelFeature<unknown, unknown> };

/**
 * 앱 채널의 JS 쪽 끝(ADR-0037). Swift가 보낸 메시지를 화면별 React 루트로 나누고, 액션을 `action` 메시지로 돌려준다.
 * 화면 자리는 #46 전까지 Swift 슬롯이 정한다. `mount`를 받으면 `[data-screen-id]`로 그 자리를 찾는다.
 */
export class AppChannelHost implements ChannelHostBridge {
  readonly #features: Map<string, ChannelFeature<unknown, unknown>>;
  readonly #screens = new Map<string, MountedScreen>();
  #receive: ((message: string) => void) | null = null;

  // 피처마다 State·Action 타입이 달라 목록에서는 타입을 지운다. 값은 Swift 코덱이 만든 것이다.
  constructor(features: ChannelFeature<any, any>[]) {
    this.#features = new Map(features.map((f) => [f.feature, f]));
  }

  /** Swift의 `receiveChannelMessage`를 잇는다. Wasm을 불러온 뒤 `start…` 전에 부른다. */
  connect(receive: (message: string) => void): void {
    this.#receive = receive;
  }

  send(message: string): void {
    const parsed = JSON.parse(message) as CoreMessage;
    if (parsed.v !== 1) {
      console.error(`RIBsChannel: unsupported version ${String(parsed.v)}`, message);
      return;
    }
    switch (parsed.op) {
      case "mount":
        this.#mount(parsed.screenId, parsed.feature);
        return;
      case "render":
        this.#render(parsed.screenId, parsed.state);
        return;
      case "unmount":
        this.#screens.get(parsed.screenId)?.root.unmount();
        this.#screens.delete(parsed.screenId);
        return;
      case "request":
        console.error("RIBsChannel: ports are not supported yet (#45)", message);
        return;
      default:
        console.error("RIBsChannel: unknown op", message);
    }
  }

  #mount(screenId: string, featureName: string): void {
    const feature = this.#features.get(featureName);
    const host = document.querySelector(`[data-screen-id="${CSS.escape(screenId)}"]`);
    if (!feature || !host) {
      console.error(`RIBsChannel: cannot mount ${featureName} (screen ${screenId})`, { feature, host });
      return;
    }
    this.#screens.get(screenId)?.root.unmount();
    this.#screens.set(screenId, { root: createRoot(host), feature });
  }

  #render(screenId: string, state: unknown): void {
    const screen = this.#screens.get(screenId);
    if (!screen) return;
    screen.root.render(screen.feature.draw(state, (action) => this.#dispatch(screenId, action)));
  }

  #dispatch(screenId: string, action: unknown): void {
    this.#receive?.(JSON.stringify({ v: 1, op: "action", screenId, action }));
  }
}
