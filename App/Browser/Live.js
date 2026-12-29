// Installed in WebKit's isolated world only after opting in for this site.
// A send gesture is a candidate. It is not a record until a new posted bubble exists.
const key = "__amberKeeperLive";
let session = globalThis[key];
const chatPath = {
  ChatGPT: /^\/(?:c|uc)\/([a-zA-Z0-9_-]+)\/?$/,
  Claude: /^\/chat\/([a-zA-Z0-9_-]+)\/?$/,
  DeepSeek: /^\/a\/chat\/s\/([a-zA-Z0-9_-]+)\/?$/
}[site];
const current = () => fixture ? conversation : location.pathname.match(chatPath)?.[1] || "";
const editor = {
  ChatGPT: '#prompt-textarea, [contenteditable="true"].ProseMirror',
  Claude: '[contenteditable="true"]:is(.ProseMirror,[role=textbox],[data-testid=chat-input])',
  DeepSeek: 'textarea:not([disabled])'
}[site];
function composer() {
  return Array.from(document.querySelectorAll(editor)).find(el =>
    el.getClientRects().length && !el.closest('nav,aside,dialog,[role=dialog],[aria-hidden=true],article,.ds-message,[data-testid=user-message],[data-is-streaming]'));
}
function value(el) {
  if (!el) return "";
  if (el instanceof HTMLTextAreaElement) return el.value;
  const parts = Array.from(el.children);
  if (parts.length && parts.every(p => p.tagName === "P"))
    return parts.map(p => p.childNodes.length === 1 && p.firstChild.nodeName === "BR" ? "" : p.innerText).join("\n");
  return el.innerText;
}

// DeepSeek's composer can expose the attachment and send icons as unnamed
// sibling buttons. Only the final control beside the editor is eligible.
function isComposerSend(el, button) {
  if (site !== "DeepSeek" || button.matches('[disabled], [aria-disabled=true], [aria-label*="Attach" i]')) return false;
  for (let parent = el.parentElement; parent && parent !== document.body; parent = parent.parentElement) {
    if (parent.querySelector(".ds-message, nav, aside")) return false;
    if (!parent.contains(button)) continue;
    const controls = Array.from(parent.querySelectorAll('button, [role=button], .ds-icon-button'))
      .filter(node => rendered(node) && (el.compareDocumentPosition(node) & Node.DOCUMENT_POSITION_FOLLOWING));
    return controls.length >= 2 && controls.at(-1) === button;
  }
  return false;
}

const alreadyListening = session?.token === token;
if (!alreadyListening) {
  session?.events.abort();
  const events = new AbortController();
  session = { token, events, turn: null, expires: 0 };
  globalThis[key] = session;
  const stop = () => {
    const next = session.candidate;
    if (next && !value(composer()).trim() && Date.now() - next.at <= 30000 && (!next.from || next.from === current())) next.stopped = true;
    else if (session.turn?.cid === current()) session.turn.stopped = true;
  };
  const remember = event => {
    if ((!fixture && !event.isTrusted) || Date.now() > session.expires) return;
    if (!fixture && (location.origin !== origin || (!current() && location.pathname !== home))) return;
    if (event.type === "keydown" && (event.key !== "Enter" || event.isComposing || event.shiftKey ||
        event.altKey || event.metaKey || event.ctrlKey)) return;
    if (event.type === "pointerdown" && event.button !== 0) return;
    if (event.type === "click" && event.target.closest("a, nav, aside")) {
      session.candidate = null;
      return;
    }
    const el = composer();
    if ((event.type === "click" || event.type === "pointerdown") &&
        event.target.closest(stopControl)) {
      stop();
      return;
    }
    if (!el) return;
    if (event.type === "keydown" && !el.contains(event.target)) return;
    if (event.type === "submit" && !event.target.contains(el)) return;
    if (event.type === "pointerdown" || event.type === "click") {
      const button = event.target.closest('button, [role=button], .ds-icon-button');
      if (!button || button.closest('aside, nav, [role=dialog], article, .ds-message')) return;
      const send = button.matches('[data-testid="send-button"], [aria-label="Send"], [aria-label="Send message" i], ' +
        '[aria-label="发送"], [aria-label="发送消息"], [title="发送"]');
      const icon = !send && isComposerSend(el, button);
      if (icon && !value(el).trim()) {
        stop();
        return;
      }
      if (!send && !icon && !(button.matches('button[type=submit]') && button.form?.contains(el))) return;
    }
    const prompt = value(el);
    if (!prompt.trim() || prompt.length > 250000) return;
    if (session.candidate?.prompt === prompt && Date.now() - session.candidate.at < 400) return;
    const prior = locate().items;
    const tail = prior.at(-1);
    const questions = prior.filter(item => item.user);
    session.warningFor = null;
    session.candidate = {
      prompt, at: Date.now(), from: current(), count: questions.length,
      user: questions.at(-1)?.node, reply: tail && !tail.user ? tail.node : null
    };
    session.wake?.();
  };
  for (const type of ["keydown", "pointerdown", "click", "submit"])
    document.addEventListener(type, remember, {capture: true, signal: events.signal});
}
session.expires = Date.now() + 4000;
const cid = current();
const candidate = session.candidate;
if (session.warningFor !== cid) session.warningFor = null;
if (candidate && candidate.from && candidate.from !== cid) session.candidate = null;
if (session.candidate && Date.now() - candidate.at > 30000) {
  session.warningFor = cid;
  session.candidate = null;
}
if (session.offer && (session.offer.cid !== cid || !session.offer.reply.isConnected)) session.offer = null;
if (session.turn && session.turn.cid !== cid) session.turn = session.previous = null;
if (session.previous?.id === priorAck) session.previous = null;
const notice = () => session.candidate ? "submitting" : session.warningFor === cid ? "unconfirmed" : "ready";

// In an otherwise idle document, wait for a confirmed gesture candidate,
// visibility change, cancellation, or a short renewal deadline. Never scan
// old messages while waiting. The next host poll revalidates the source.
if (waitWhenIdle && alreadyListening && !session.candidate && !session.turn &&
    !session.previous && !session.offer && !session.warningFor && !session.wake) {
  const awakened = await new Promise(resolve => {
    const signal = session.events.signal;
    const finish = active => {
      clearTimeout(timer);
      signal.removeEventListener("abort", abort);
      document.removeEventListener("visibilitychange", wake);
      if (session.wake === wake) delete session.wake;
      resolve(active);
    };
    const wake = () => finish(true);
    const abort = () => finish(false);
    // A renewal is a wake, not a cancellation. Re-arm promptly; otherwise
    // every timeout adds the ordinary polling interval to a nearby submission.
    const timer = setTimeout(wake, 1550);
    session.wake = wake;
    signal.addEventListener("abort", abort, {once:true});
    document.addEventListener("visibilitychange", wake, {once:true});
  });
  return {status:notice(), awakened};
}
// Refresh the gesture listener while idle without walking the chat history.
if (!cid || (!session.candidate && !session.turn))
  return {status:notice(), awakened:waitWhenIdle && !alreadyListening};
const {items, strategy, pending} = snapshot();
const last = items.findLastIndex(item => item.user);
const user = items[last]?.node;
const info = {strategy, count:items.length, users:items.filter(x => x.user).length};
// A windowed transcript can remove a question while appending another one.
// The new bubble must follow the previous tail, never precede it. A remounted
// transcript without a surviving boundary still needs an increased count.
function appended(before) {
  if (user === before.user) return false;
  if (before.reply && items.some(item => item.node === before.reply))
    return items[last - 1]?.node === before.reply && !items[last - 1].user;
  const previous = items.findIndex(item => item.user && item.node === before.user);
  if (previous >= 0) return previous < last;
  // A full redraw and older pagination can raise the count too. When the
  // prior prompt was identical, require a surviving boundary instead.
  return info.users > before.count &&
    (!before.user || !matches({node:before.user}, before.prompt));
}
if (session.candidate && user && appended(candidate) &&
    !value(composer()).trim() && matches(items[last], candidate.prompt)) {
  session.offer = null;
  const old = session.turn;
  session.previous = keepPrevious && old && old.id !== ack && !old.finished && !old.stopped &&
    items[last - 2]?.node === old.node ? old : null;
  session.turn = {cid, node:user, prompt:candidate.prompt, id:nextID, position:last, predecessor:items[last - 1]?.node,
                  stopped:!!candidate.stopped, lastAnswer:"", since:0};
  session.candidate = null;
}
// An unconfirmed gesture must not interrupt the previously accepted turn.
// A restored page cannot establish the identity of a previous submission.
const turn = session.turn;
if (!turn || (!session.previous && (turn.finished || turn.id === ack))) {
  session.turn = null;
  return {status:notice()};
}
if (!readAnswer) {
  return {status:"turn", id:turn.id, prompt:turn.prompt, conversation:cid};
}
// If a long answer pushes its own question offscreen, follow only the
// exact answer node already paired with that question in this conversation.
const replyOnly = !user && items.length === 1 && items[0].node === turn.reply;
if (!user && !replyOnly) return {status:"missing", ...info};
if (!replyOnly && turn.node !== user) {
  // The previous answer is a stronger anchor than a shifting list index.
  const anchored = turn.predecessor && items[last - 1]?.node === turn.predecessor;
  if (!matches(items[last], turn.prompt)) return {status:"different", ...info};
  if (!anchored && (last !== turn.position ||
      items.some((item, i) => i !== last && item.user && matches(item, turn.prompt))))
    return {status:"changed", ...info};
  turn.node = user;
}

function readReply(bound, reply, generating) {
  if (!reply || reply.user) return null;
  bound.reply = reply.node;
  const text = answer(reply)?.text;
  if (!text?.trim() || text.length > 1000000) return null;
  const failed = reply.node.querySelector('[role=alert], [data-testid="error-message"]');
  const streaming = reply.node.matches('[data-is-streaming="true"]') ||
    nodes(reply.node, '[data-is-streaming="true"]').length > 0;
  const finished = !bound.stopped && !failed && !generating && !streaming && ended(reply.node, items);
  if (!finished || bound.lastAnswer !== text || !bound.since) {
    bound.lastAnswer = text;
    bound.since = finished ? Date.now() : 0;
  }
  return {answer:text, ended:finished, complete:finished && Date.now() - bound.since >= 1200};
}

// The new prompt must be saved immediately. Keep checking its direct
// predecessor independently until Swift has persisted the stable tail.
let prior = null;
const old = session.previous;
if (old && items[last - 2]?.node === old.node &&
    items[last - 2].user && matches(items[last - 2], old.prompt)) {
  const result = readReply(old, items[last - 1], false);
  if (result?.complete) prior = {id:old.id, answer:result.answer};
}
if (ack === turn.id || turn.finished) {
  turn.finished = true;
  turn.lastAnswer = "";
  return {status:notice(), prior};
}
const result = last + 2 === items.length ? readReply(turn, items[last + 1], pending) : null;
if (result?.complete && !keepPrevious) {
  session.offer = {cid, id:turn.id, node:turn.node, reply:turn.reply, prompt:turn.prompt};
}
return {status:"turn", id:turn.id, prompt:turn.prompt, conversation:cid, notice:notice(), prior, generating:pending, ...result};
