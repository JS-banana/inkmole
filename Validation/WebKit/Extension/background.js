// Only the validation app loads this extension. Never forward headers or cookies.
const send = (message) => browser.runtime.sendNativeMessage("com.amberkeeper.validation", message);
const onlyChat = { urls: ["http://127.0.0.1/chat", "https://127.0.0.1/chat"] };
browser.webRequest.onBeforeRequest.addListener(event => {
  if (event.method !== "POST") return;
  const decoder = new TextDecoder();
  const chunks = event.requestBody?.raw ?? [];
  let text = "";
  for (const part of chunks) {
    if (part.bytes) text += decoder.decode(part.bytes, { stream: true });
  }
  send({ phase: "request", id: event.requestId, text: text + decoder.decode() });
}, onlyChat, ["requestBody"]);

browser.webRequest.onResponseStarted.addListener(event => {
  send({ phase: "started", id: event.requestId, fields: Object.keys(event).sort() });
}, onlyChat);
browser.webRequest.onCompleted.addListener(event => {
  send({ phase: "response", id: event.requestId, status: event.statusCode,
    fields: Object.keys(event).sort() });
}, onlyChat);
send({ phase: "ready" });
