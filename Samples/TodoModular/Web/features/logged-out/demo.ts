// 이 피처만 띄운다. 다른 피처의 뷰와 어댑터는 불러오지 않는다.
import { startWithChannel } from "../../support/app-channel";
import { loggedOutView } from "./adapter";

await startWithChannel({ LoggedOut: loggedOutView }, (exports, host) => exports.startLoggedOutDemo(host));
