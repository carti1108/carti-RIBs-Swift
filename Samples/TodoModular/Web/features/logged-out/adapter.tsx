import { featureView } from "../../support/channel-tree";
import { LoggedOutView } from "./view";

/** 어댑터(ADR-0027). 앱 채널(ADR-0037)에서 받은 생성 타입을 순수 뷰에 넘긴다. */
export const loggedOutView = featureView<"LoggedOut">((state, dispatch) => (
  <section id="loggedOut">
    <LoggedOutView
      errorMessage={state.errorMessage}
      isLoading={state.isLoading}
      onLogin={(rawName) => dispatch({ kind: "loginTapped", rawName })}
    />
  </section>
));
