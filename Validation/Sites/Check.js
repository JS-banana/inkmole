const {items, strategy, pending} = snapshot();
const result = [];
let markers = 0;
for (let i = 0; i < items.length; i++) {
  const input = items[i];
  if (!input.user) continue;
  // Identify by role before checking a synthetic marker. Do not match fragments of the expected body.
  const q = question(input);
  if (/\bAK5[123]\b/.test(q)) markers++;
  // Never evaluate an unrelated answer or a conversation outside this test.
  const index = examples.findIndex(({prompt}) => q.startsWith(prompt.split("\n")[0]));
  if (index < 0) continue;
  const expected = examples[index];
  const row = { index, qBytes: byteCount(q), qOK: q === expected.prompt,
                aBytes: 0, rawBytes: 0, aOK: false, ended: false, ambiguous: false };
  result.push(row);
  const reply = items[i + 1];
  if (!reply || reply.user) continue;
  if (items[i + 2] && !items[i + 2].user) {
    row.ambiguous = true;
    continue;
  }
  const output = answer(reply);
  if (!output) { row.ambiguous = true; continue; }
  row.rawBytes = output.rawBytes;
  row.aBytes = byteCount(output.text);
  row.aOK = output.text === expected.answer;
  row.ended = (!pending || i + 2 < items.length) && ended(reply.node, items);
}
return {pending, items: items.length, users: items.filter(item => item.user).length, markers, strategy, rows: result};
