import type { Int64, TodoListViewAction, TodoListViewState } from "../../support/generated/view-state";
import { reactFeature } from "../../support/react-feature";
import { TodoListView } from "./view";

/** 어댑터(ADR-0027). 앱 채널(ADR-0037)에서 받은 생성 타입을 순수 뷰에 넘긴다. */
export const todoListView = reactFeature<TodoListViewState, TodoListViewAction>((state, dispatch) => (
  <TodoListView
    items={state.todos}
    isLoading={state.isLoading}
    errorMessage={state.errorMessage}
    notice={state.notice}
    // 순수 뷰는 상태에서 받은 id를 그대로 돌려준다. 브랜드만 다시 붙인다.
    onSelect={(id) => dispatch({ kind: "todoTapped", id: id as Int64 })}
    onRetry={() => dispatch({ kind: "retryTapped" })}
    onFileReceived={(name, text) => dispatch({ kind: "fileReceived", name, text })}
  />
));
