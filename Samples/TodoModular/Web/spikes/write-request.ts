// 쓰기 요청 스파이크(#31). 결과는 Swift가 `#result`에 쓴다. 뷰와 어댑터는 불러오지 않는다.
//   ?api=<다른 출처 주소>&token=<토큰>&title=<제목>                      공유 클라이언트로 `POST /todos`
//   ?api=...&token=...&method=PATCH&path=/todos/7&body=<JSON>           요청 하나를 그대로 보낸다
// 요청은 Swift가 앱 채널로 부르고 이 페이지의 `fetch` 처리가 보낸다(ADR-0043). 화면이 없어 화면 메시지는 오지 않는다.
import { createChannelStore } from "../support/generated/view-state";
import { fetchHTTPTransport } from "../support/fetch-transport";
import { init } from "../support/swift";

const params = new URLSearchParams(location.search);
const get = (name: string) => params.get(name) ?? "";
let receive: (message: string) => void = () => {
  throw new Error("RIBsChannel: Swift is not loaded yet");
};
const store = createChannelStore((message) => receive(message), console.error, { HTTPTransport: fetchHTTPTransport(get("api")) });
const { exports } = await init();
receive = (message) => exports.receiveChannelMessage(message);
const host = { send: (message: string) => store.send(message) };
if (params.has("method")) {
  exports.runTransportSpike(host, get("token"), get("method"), get("path"), get("body"));
} else {
  exports.runWriteRequestSpike(host, get("token"), get("title"));
}
