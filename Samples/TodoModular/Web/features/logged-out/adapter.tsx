import type { ChannelFeature } from "../../support/channel-host";
import type { LoggedOutViewAction, LoggedOutViewState } from "../../support/generated/view-state";
import { LoggedOutView } from "./view";

/** 어댑터(ADR-0027). 앱 채널(ADR-0037)에서 받은 생성 타입을 순수 뷰에 넘긴다. */
export const loggedOutFeature: ChannelFeature<LoggedOutViewState, LoggedOutViewAction> = {
  feature: "LoggedOut",
  draw: (state, dispatch) => (
    <LoggedOutView
      errorMessage={state.errorMessage}
      isLoading={state.isLoading}
      onLogin={(rawName) => dispatch({ kind: "loginTapped", rawName })}
    />
  ),
};
