// 전체 앱. 피처별 어댑터를 모두 넘기고, 조립은 Swift `TodoAppRoot`가 한다.
// LoggedOut은 앱 채널(ADR-0037)로, 나머지 화면은 화면별 뷰로 잇는다(#44에서 채널로 옮긴다).
import { loggedOutFeature } from "./features/logged-out/adapter";
import { LoggedInAdapter } from "./features/logged-in/adapter";
import { TodoDetailAdapter } from "./features/todo-detail/adapter";
import { TodoListAdapter } from "./features/todo-list/adapter";
import { AppChannelHost } from "./support/channel-host";
import { init } from "./support/swift";

const host = new AppChannelHost([loggedOutFeature]);
const { exports } = await init();
host.connect((message) => exports.receiveChannelMessage(message));
exports.startTodoApp(host, new LoggedInAdapter(), new TodoListAdapter(), new TodoDetailAdapter());
