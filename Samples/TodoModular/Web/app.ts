// 전체 앱. 피처 뷰를 모두 앱 채널(ADR-0037)에 등록하고, 조립은 Swift `TodoAppRoot`가 한다.
import { loggedInView } from "./features/logged-in/adapter";
import { loggedOutView } from "./features/logged-out/adapter";
import { todoDetailView } from "./features/todo-detail/adapter";
import { todoListView } from "./features/todo-list/adapter";
import { startWithChannel } from "./support/app-channel";
import { benchHTTPTransport, benchTodoCount } from "./support/bench";
import { fetchHTTPTransport } from "./support/fetch-transport";

// 할 일 API는 같은 출처의 `/api`다. 개발 서버와 빌드 결과에는 정적 JSON(`public/api/todos`)이 있다.
await startWithChannel(
  { LoggedOut: loggedOutView, LoggedIn: loggedInView, TodoList: todoListView, TodoDetail: todoDetailView },
  (exports, host) => exports.startTodoApp(host),
  {
    HTTPTransport: benchTodoCount === undefined
      ? fetchHTTPTransport("/api")
      : benchHTTPTransport(benchTodoCount, fetchHTTPTransport("/api")),
  },
);
