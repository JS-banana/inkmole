// Confirm only the specific turn offered in this document. An in-place
// regeneration, a remount or a reload invalidates the old offer.
const session = globalThis.__amberKeeperLive;
const offer = session?.offer;
if (session?.token !== token || !offer || offer.id !== id || offer.cid !== conversation) return null;
const {items, pending} = snapshot();
const input = items.at(-2);
const reply = items.at(-1);
if (pending || !input?.user || reply?.user || input.node !== offer.node || reply?.node !== offer.reply ||
    !matches(input, offer.prompt) || !ended(reply.node, items) ||
    reply.node.querySelector('[role=alert], [data-testid="error-message"]')) return null;
const text = answer(reply)?.text;
return text && text.length <= 1000000 ? text : null;
