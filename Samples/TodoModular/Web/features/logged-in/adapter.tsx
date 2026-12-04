import type { ReactNode } from "react";
import { ChannelScreenView, featureView } from "../../support/channel-tree";
import { useDetailHistory } from "./detail-history";
import { LoggedInView } from "./view";

/**
 * 어댑터(ADR-0027). 앱 채널(ADR-0037)에서 받은 생성 타입을 순수 뷰에 넘긴다.
 * 자식은 `LoggedInSlot`의 두 자리다(ADR-0041). 이 셸은 상세가 있으면 목록 대신 상세를 보여 주고,
 * 상세를 브라우저 기록 항목 하나로 둔다(ADR-0030, ADR-0048).
 */
export const loggedInView = featureView<"LoggedIn">((state, dispatch, screen) => (
  <LoggedInScreen
    detailScreenId={screen.slots.detail}
    onBrowserLeftDetail={() => dispatch({ kind: "detailDismissedByUser" })}
  >
    <LoggedInView
      userName={state.userName}
      // 경과 초라 number 범위를 넘지 않는다.
      sessionSeconds={Number(state.sessionSeconds)}
      onLogout={() => dispatch({ kind: "logoutTapped" })}
    >
      <ChannelScreenView screenId={screen.slots.detail ?? screen.slots.list} />
    </LoggedInView>
  </LoggedInScreen>
));

function LoggedInScreen({
  detailScreenId,
  onBrowserLeftDetail,
  children,
}: {
  detailScreenId: string | undefined;
  onBrowserLeftDetail: () => void;
  children: ReactNode;
}) {
  useDetailHistory(detailScreenId, onBrowserLeftDetail);
  return <section id="loggedIn">{children}</section>;
}
