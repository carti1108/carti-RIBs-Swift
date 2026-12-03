// 이 피처만 띄운다. 다른 피처의 뷰와 어댑터는 불러오지 않는다.
import { startWithChannel } from "../../support/app-channel";
import { todoDetailView } from "./adapter";

await startWithChannel({ TodoDetail: todoDetailView }, (exports, host) => exports.startTodoDetailDemo(host));
