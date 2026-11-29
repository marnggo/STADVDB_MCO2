// TransactionService: every read-write on a node goes through runTransaction().
//
// STEP 3 (Concurrency Control, Bea): this is the plug-in point.
//   - Pick the isolation level with ISOLATION_LEVEL in .env (justify it in the report).
//   - Need row locks? Do `SELECT ... FOR UPDATE` on `conn` inside the fn you pass in.
//   - Need to slow a transaction down to demo overlap? Add a `DO SLEEP(n)` inside fn.
import { pools } from './nodes.js';

const LEVELS = ['READ UNCOMMITTED', 'READ COMMITTED', 'REPEATABLE READ', 'SERIALIZABLE'];
export const ISOLATION = process.env.ISOLATION_LEVEL || 'REPEATABLE READ';
if (!LEVELS.includes(ISOLATION)) throw new Error(`ISOLATION_LEVEL must be one of: ${LEVELS.join(', ')}`);

export async function runTransaction(node, fn) {
  const conn = await pools[node].getConnection();
  try {
    await conn.query(`SET TRANSACTION ISOLATION LEVEL ${ISOLATION}`); // applies to the next transaction only
    await conn.beginTransaction();
    const result = await fn(conn);
    await conn.commit();
    return result;
  } catch (e) {
    await conn.rollback().catch(() => {});
    throw e;
  } finally {
    conn.release();
  }
}
