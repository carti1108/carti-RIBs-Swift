import type { TodoDetailViewAction, TodoDetailViewState } from "../../support/generated/view-state";
import { reactFeature } from "../../support/react-feature";
import { TodoDetailView } from "./view";

/** 어댑터(ADR-0027). 앱 채널(ADR-0037)에서 받은 생성 타입을 순수 뷰에 넘긴다. */
export const todoDetailView = reactFeature<TodoDetailViewState, TodoDetailViewAction>((state, dispatch) => (
  <TodoDetailView
    title={state.title}
    isDone={state.isDone}
    notice={state.notice}
    onBack={() => dispatch({ kind: "backTapped" })}
    onToggleDone={() => dispatch({ kind: "toggleDoneTapped" })}
    onTitleCopied={(succeeded) => dispatch({ kind: "titleCopied", succeeded })}
  />
));
