// 이 피처만 띄운다. 다른 피처의 뷰와 어댑터는 불러오지 않는다.
import { AppChannelHost } from "../../support/channel-host";
import { init } from "../../support/swift";
import { loggedOutFeature } from "./adapter";

const host = new AppChannelHost([loggedOutFeature]);
const { exports } = await init();
host.connect((message) => exports.receiveChannelMessage(message));
exports.startLoggedOutDemo(host);
