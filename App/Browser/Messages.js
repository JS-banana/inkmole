// Only run in the isolated client world on the approved main document.
if (window !== window.top || (fixture ? location.href !== "about:blank" :
    location.origin !== origin || location.pathname !== path)) return null;

const rendered = node => (node.getClientRects().length > 0 || getComputedStyle(node).display === "contents")
  && getComputedStyle(node).visibility !== "hidden"
  && !node.closest('aside, nav, textarea, [contenteditable="true"], [aria-hidden="true"], [hidden], [role="dialog"]');
const visible = node => rendered(node) && !node.closest("form");
const nodes = (root, query) => Array.from(root.querySelectorAll(query)).filter(visible);
const byteCount = text => new TextEncoder().encode(text).length;
const body = document.body;
// Only escaped class names and labels are configurable. No custom script or arbitrary CSS.
const classes = names => names.map(name => "." + CSS.escape(name)).join(",");
const labels = names => names.flatMap(name => {
  const value = CSS.escape(name);
  return ["[aria-label=" + value + "]", "[title=" + value + "]"];
}).join(",");
const deepAnswer = classes(rules.deepSeekAnswerClasses);
const reasoning = '.ds-think-content, [data-testid="thinking-block"], [data-testid="reasoning"], [data-message-author-role="tool"]';
function messageText(node) {
  // Accessible speaker labels and controls are outside the message, even when
  // the layout puts them in the same list item. Preserve all text inside it.
  const skip = 'button, [role="button"], [role="toolbar"], [aria-hidden=true], [hidden], .sr-only,' + reasoning;
  // Some WebKit versions add a layout break to a wrapper's innerText. Read
  // the lone visible pre itself. Even a text sibling rules out this shortcut.
  const only = node.childNodes.length === 1 ? node.firstElementChild : null;
  if (only?.localName === "pre") {
    return !only.matches(skip) && visible(only) ? messageText(only) : "";
  }
  if (node.matches("ol,ul")) {
    const start = node.start || 1;
    return Array.from(node.children).filter(el => el.tagName === "LI" && visible(el))
      .map((el, i) => (node.tagName === "OL" ? (start + i) + ". " : "• ") + messageText(el)).join("\n");
  }
  if (!node.querySelector(skip + ",h4,h5,h6,[role=heading],ol,ul")) return node.innerText;
  const parts = [];
  for (const child of node.childNodes) {
    if (child.nodeType === Node.TEXT_NODE && child.data.trim()) parts.push(child.data);
    if (child.nodeType !== Node.ELEMENT_NODE || child.matches(skip) || !visible(child)) continue;
    if (child.matches("h4,h5,h6,[role=heading]") &&
        /^(you said|chatgpt said|你说|chatgpt 说)[：:]?$/i.test(child.textContent.trim())) continue;
    const value = messageText(child);
    if (value !== "") parts.push(value);
  }
  return parts.join("\n");
}
if (!body) return null;

function locate() {
  let items;
  let strategy = "role";
  if (site === "ChatGPT") {
    items = nodes(body, '[data-message-author-role="user"], [data-message-author-role="assistant"]')
      .map(node => ({ node, user: node.dataset.messageAuthorRole === "user" }));
    const turns = nodes(body, '[data-turn="user"], [data-turn="assistant"]');
    // The optimistic user message and final assistant can expose different inner markup.
    if (turns.length && turns.some(node => node.dataset.turn === "user")) {
      strategy = "turn";
      items = turns.map(node => ({ node, user: node.dataset.turn === "user" }));
    }
    if (!items.length) {
      // Guest pages expose the speaker as a visually hidden heading or ARIA label.
      strategy = "heading";
      const heads = "h4, h5, h6, [role=heading]";
      function speaker(h) {
        const label = (h.getAttribute("aria-label") || h.textContent).trim();
        if (/^(you said|你说)/i.test(label)) return "user";
        if (/^(chatgpt said|chatgpt 说)/i.test(label)) return "assistant";
        return null;
      }
      items = [...body.querySelectorAll(heads)].filter(speaker).flatMap(h => {
        let node = h.closest("li, article, [role=listitem]") || h.parentElement;
        if (!node || node.querySelectorAll(heads).length !== 1) return [];
        while (node.parentElement && !node.matches("li, article, [role=listitem]") &&
               node.parentElement.querySelectorAll(heads).length === 1 &&
               !node.parentElement.querySelector("[contenteditable=true],textarea")) node = node.parentElement;
        return visible(node) ? [{node, user: speaker(h) === "user"}] : [];
      });
      if (!items.length) {
        // The guest conversation list may have ARIA-only headings with no text node.
        strategy = "list";
        const cells = nodes(body, 'ol[aria-label="Conversation"] > li, [role=list][aria-label="Conversation"] > [role=listitem]');
        items = cells.map(node => ({node, user: !node.querySelector('[aria-label="DIL content"], [aria-label="Response actions"]')}));
      }
    }
  } else if (site === "Claude") {
    items = nodes(body, '[data-testid="user-message"], [data-is-streaming]')
      .filter(node => !node.parentElement?.closest('[data-is-streaming], [data-testid="user-message"]'))
      .map(node => ({ node, user: node.matches('[data-testid="user-message"]') }));
  } else if (site === "DeepSeek") {
    items = nodes(body, ".ds-message, .fbb737a4")
      .filter(node => !node.parentElement?.closest(".ds-message, .fbb737a4"))
      .map(node => ({ node, user: !node.querySelector(deepAnswer) }));
  } else return null;
  return {items, strategy};
}

const stopControl = '[data-testid="stop-button"], :is(button,[role=button],.ds-icon-button):is([aria-label^="Stop"],[aria-label*="停止"])';
function snapshot() {
  const pending = [...body.querySelectorAll(stopControl + ', [data-is-streaming="true"]')].some(rendered);
  return { ...locate(), pending };
}
const answerControl = "[data-testid='copy-turn-action-button'],[data-testid='good-response-turn-action-button']," + labels(rules.completionLabels);
function ended(root, items) {
  const turn = root.closest("article, [data-turn-id], [data-turn], li, [role=listitem], [data-testid^=conversation-turn]") || root;
  if (root.dataset.isStreaming === "false") return true;
  if (nodes(root, answerControl).length) return true;
  if (turn !== root && !items.some(({node}) => node !== root && turn.contains(node)) &&
      nodes(turn, answerControl).length) return true;
  if (site === "ChatGPT") {
    // The signed-in layout may put its action strip outside the message or
    // article. Restrict it to the range after this answer and before the next turn.
    const index = items.findIndex(item => item.node === root);
    const next = items[index + 1]?.node;
    const later = nodes(body, answerControl).filter(el =>
      (root.compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING) &&
      (!next || (el.compareDocumentPosition(next) & Node.DOCUMENT_POSITION_FOLLOWING)));
    if (index >= 0 && later.length && !later.some(el => el.closest("pre"))) return true;
    const controls = nodes(turn, "button").filter(el => !el.closest("pre, code") && !el.closest("[contenteditable=true]"));
    if (turn !== root && !items.some(({node}) => node !== root && turn.contains(node)) &&
        controls.length >= 3 && controls.some(el => el.hasAttribute("aria-haspopup"))) return true;
  }
  if (site === "Claude") return false;
  // Never borrow completion controls from another turn.
  for (let row = root.parentElement; row && row !== body; row = row.parentElement) {
    if (items.some(({node}) => node !== root && row.contains(node))) break;
    const controls = nodes(row, site === "DeepSeek"
      ? answerControl + "," + labels(rules.deepSeekCompletionLabels) : answerControl);
    if (controls.some(el => !root.contains(el) && (root.compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING)))
      return true;
  }
  return false;
}


function question(input) {
  const bodies = site === "ChatGPT"
    ? nodes(input.node, '[data-testid="user-message"],' + classes(rules.chatGPTInputClasses)) : [];
  return messageText(bodies.length === 1 ? bodies[0] : input.node);
}
function answer(reply) {
  const root = reply.node;
  const selector = {
    ChatGPT: classes(rules.chatGPTAnswerClasses) + ",[aria-label='DIL content']",
    Claude: classes(rules.claudeAnswerClasses),
    DeepSeek: deepAnswer
  }[site];
  let candidates = nodes(root, selector).filter(node => !node.parentElement?.closest(selector));
  candidates = candidates.filter(el => !el.closest(reasoning));
  if (!candidates.length && (root.matches(reasoning) || root.querySelector(reasoning))) return null;
  if (!candidates.length) candidates = [root];
  if (candidates.length > 1) {
    if (site !== "ChatGPT") return null;
    const text = candidates.map(messageText).join("\n\n");
    return {text, rawBytes: byteCount(text)};
  }
  const block = candidates[0];
  let text = messageText(block);
  const rawBytes = byteCount(text);
  // A standalone language badge can label a code-only response. Never remove
  // arbitrary prose, or reconstruct missing whitespace from the reference.
  const code = nodes(block, "pre").filter(el => !el.closest(reasoning));
  if (code.length === 1 && !code[0].querySelector(reasoning)) {
    const outside = block.cloneNode(true);
    outside.querySelectorAll("pre, button, [role=button], [aria-hidden=true]," + reasoning).forEach(el => el.remove());
    const label = outside.textContent.trim();
    if (!label || /^python$/i.test(label)) text = code[0].innerText;
  }
  if (/^(python|Python)\ndef /.test(text) &&
      nodes(root, '[aria-label="Copy code"], [data-testid="copy-code-button"], [aria-label="复制代码"]').length === 1) {
    text = text.slice(text.indexOf("\n") + 1);
  }
  return {text, rawBytes};
}

// Match posted text to the real send, retaining the original composer whitespace.
function matches(item, prompt) {
  const same = text => text.replace(/\s+/g, " ").trim();
  const expected = same(prompt);
  const node = item.node;
  const texts = [question(item), node.innerText, node.textContent];
  if (texts.some(text => same(text) === expected)) return true;
  const content = nodes(node, '[data-testid="user-message"], .whitespace-pre-wrap, .whitespace-break-spaces');
  return content.length === 1 && same(content[0].innerText) === expected;
}
