// A one-shot read of the current transcript. No listeners or local text on the page.
const {items, pending} = snapshot();
if (items.length > 2000) return null;
let bytes = 0;
const rows = [];
// A virtualized page may start partway through an earlier reply.
// It can still prove an exact range, never the entire conversation.
const leadingReply = items[0]?.user === false;
let ambiguous = false;
for (let i = leadingReply ? 1 : 0; i < items.length; i++) {
  if (!items[i].user) { ambiguous = true; continue; }
  const prompt = question(items[i]);
  const reply = items[i + 1];
  const paired = reply && !reply.user;
  const text = readAnswer && paired ? answer(reply)?.text : null;
  if (!prompt.trim() || (readAnswer && !text?.trim())) ambiguous = true;
  bytes += byteCount(prompt) + byteCount(text || "");
  if (bytes > 16000000) return null;
  rows.push({prompt, answer:text ?? null});
  if (paired) i++;
}
return {rows, ambiguous, pending, leadingReply};
