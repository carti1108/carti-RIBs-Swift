import type { ReactNode } from "react";
import { createRoot, type Root } from "react-dom/client";
import type { ChannelFeatureView } from "./generated/view-state";

/** 화면의 자식 자리를 이름으로 찾는다. #46 전까지 자리는 Swift 슬롯이 채운다. */
export type SlotLookup = (name: string) => Element | null;

type Draw<State, Action> = (state: State, dispatch: (action: Action) => void, slot: SlotLookup) => ReactNode;

/**
 * 생성 디스패처의 피처 뷰를 React 루트로 구현한다(ADR-0037).
 * `mount`를 받으면 Swift가 만든 자리(`[data-screen-id]`)를 찾아 루트를 만들고, `render`마다 상태 스냅숏을 그린다.
 */
export function reactFeature<State, Action>(draw: Draw<State, Action>): ChannelFeatureView<State, Action> {
  const screens = new Map<string, { root: Root; dispatch: (action: Action) => void; slot: SlotLookup }>();
  return {
    mount(screenId, dispatch) {
      const host = document.querySelector(`[data-screen-id="${CSS.escape(screenId)}"]`);
      if (!host) {
        console.error(`RIBsChannel: no host element for screen ${screenId}`);
        return;
      }
      screens.get(screenId)?.root.unmount();
      const slot: SlotLookup = (name) =>
        document.querySelector(`[data-slot-of="${CSS.escape(screenId)}"][data-slot="${CSS.escape(name)}"]`);
      screens.set(screenId, { root: createRoot(host), dispatch, slot });
    },
    render(screenId, state) {
      const screen = screens.get(screenId);
      screen?.root.render(draw(state, screen.dispatch, screen.slot));
    },
    unmount(screenId) {
      screens.get(screenId)?.root.unmount();
      screens.delete(screenId);
    },
  };
}
