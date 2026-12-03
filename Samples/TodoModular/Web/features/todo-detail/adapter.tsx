import { featureView } from "../../support/channel-tree";
import { TodoDetailView } from "./view";

/** 어댑터(ADR-0027). 앱 채널(ADR-0037)에서 받은 생성 타입을 순수 뷰에 넘긴다. */
export const todoDetailView = featureView<"TodoDetail">((state, dispatch) => (
  <section id="todoDetail">
    <TodoDetailView
      title={state.title}
      isDone={state.isDone}
      notice={state.notice}
      onBack={() => dispatch({ kind: "backTapped" })}
      onToggleDone={() => dispatch({ kind: "toggleDoneTapped" })}
      onTitleCopied={(succeeded) => dispatch({ kind: "titleCopied", succeeded })}
    />
  </section>
));
