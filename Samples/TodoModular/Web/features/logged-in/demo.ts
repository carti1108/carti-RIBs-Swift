// 이 피처와 자식 피처(목록·상세)만 띄운다. 자식은 가짜 의존성으로 만든 실제 피처다.
import { startWithChannel } from "../../support/app-channel";
import { todoDetailView } from "../todo-detail/adapter";
import { todoListView } from "../todo-list/adapter";
import { loggedInView } from "./adapter";

await startWithChannel(
  { LoggedIn: loggedInView, TodoList: todoListView, TodoDetail: todoDetailView },
  (exports, host) => exports.startLoggedInDemo(host),
);
