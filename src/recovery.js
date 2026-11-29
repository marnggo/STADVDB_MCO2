// STEP 4 (Failure & Recovery, Miguel): this is the plug-in point.
//
// onReplicationFailure() is called whenever a write committed on its first node
// but could not be copied to the other node (offline, timeout, error).
// `change` is a self-contained, idempotent record:
//   { type: 'upsert' | 'delete', row: { payment_id, customer_name, store_id, amount, payment_date } }
// so recovery can simply replay it with applyChange(node, change) from src/router.js.
//
// Default behaviour: keep it in memory so the UI can show the backlog.
// shortcut: in-memory list is lost on app restart; replace with a durable log table + replay-on-recovery for Step 4.
export const pending = [];

export function onReplicationFailure({ node, change, error }) {
  pending.push({ node, change, error, at: new Date().toISOString() });
  console.error(`[replication] ${change.type} #${change.row.payment_id} -> ${node} failed: ${error}`);
}
