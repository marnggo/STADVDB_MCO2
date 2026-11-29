# STADVDB MCO2: SimplifiedPayment DDBMS web app

Node 22 + Express 5 + mysql2, plain HTML/JS frontend (no build step).

```
server.js            HTTP API + static frontend
src/nodes.js         connection pools for server0/1/2, health check, global-id safeguard
src/router.js        query router: read routing, write routing, replication
src/transaction.js   TransactionService: isolation level + BEGIN/COMMIT   <- Step 3 (Bea)
src/recovery.js      failed-replication hook / queue                       <- Step 4 (Miguel)
src/reports.js       text-based reports + node sync audit
public/              UI: payments CRUD + search, node inspector, reports
sql/schema.sql       DDL, fragment CHECK guards, AUTO_INCREMENT safeguard, app user
test/                unit tests (npm test)
```

## How it works

| | |
|---|---|
| Fragmentation | server0 = all rows, server1 = `store_id = 1`, server2 = `store_id = 2` |
| Session node | The node a request "acts from": the **Acting as node** dropdown (sent as `X-Node`), defaulting to this server's `NODE_ID`. Open two tabs as different nodes to run concurrent transactions. |
| Writes | Insert/update/delete go to the central node **and** the row's fragment. If the session node holds the row, it writes first and replicates to the other (fragment → central, or central → fragment). Otherwise central writes first. If the first node is down, the second becomes primary and the missed copy goes to `recovery.js`. |
| Reads | Served by one node that holds every matching row, preferring the session node. If none is up, server1 and server2 are queried and merged. Every response says which node served it. |
| IDs | New `payment_id`s never collide: each node generates ids in its own residue mod 3, starting above 1,000,000 (see `sql/schema.sql`). Replicated rows keep their id. |
| store_id | It's the fragmentation key, so editing it is blocked. Delete and re-insert instead. |

API: `GET /api/health`, `GET /api/payments?q=&store=&id=&limit=&offset=&node=`, `GET/PUT/DELETE /api/payments/:id`, `POST /api/payments`, `GET /api/reports`, `GET /api/replication/pending`.

## Teammate hooks

- **Step 3 (Bea):** set `ISOLATION_LEVEL` in `.env`. All writes run through `runTransaction(node, fn)` in `src/transaction.js`. Add `SELECT ... FOR UPDATE` or `DO SLEEP(n)` inside `fn` for locking or demo timing.
- **Step 4 (Miguel):** `onReplicationFailure({ node, change, error })` in `src/recovery.js` gets every missed write as an idempotent record. Replay it with `applyChange(node, change)` from `src/router.js`. The default queue is in-memory only (lost on restart), so swap it for a log table plus replay-on-recovery.

## Local dev

```
cp .env.example .env     # use the 103.231.240.136:6100X block, fill passwords
npm install
npm test
npm start                # http://localhost:3000
```

---

## Where things run

| Part | Where |
|---|---|
| Web app, 3 copies (`mco2-server0`, `mco2-server1`, `mco2-server2`) | **Render**, free web services, created from `render.yaml` |
| MySQL, 3 nodes (server0 = all rows, server1 = store 1, server2 = store 2) | **CCS VMs**, reached at `103.231.240.136` ports `61003`, `61004`, `61005` |

Each Render service is the same code with a different `NODE_ID`, so each one "is" one node.

## 1. Databases on the CCS VMs (Rachel)

VMs (from `CCS Cloud Access/CloudAccess.xlsx`):

| Node | SSH | MySQL (public) |
|---|---|---|
| server0 | `ssh -p 20004 root@103.231.240.136` | `103.231.240.136:61003` |
| server1 | `ssh -p 20005 root@103.231.240.136` | `103.231.240.136:61004` |
| server2 | `ssh -p 20006 root@103.231.240.136` | `103.231.240.136:61005` |

On **each** VM, over SSH:

1. Check what's installed: `mysql --version` (MySQL 8 or MariaDB both work).
2. Accept outside connections: set `bind-address = 0.0.0.0` in `/etc/mysql/mysql.conf.d/mysqld.cnf` (MySQL)
   or `/etc/mysql/mariadb.conf.d/50-server.cnf` (MariaDB), then `systemctl restart mysql` (or `mariadb`).
3. Run `sql/schema.sql`, load the data (server0 every row, server1 only `store_id = 1`, server2 only
   `store_id = 2`, keeping sakila's `payment_id`), add the fragment `CHECK` on server1 and server2, and run
   the `AUTO_INCREMENT = 1000000` line on all three **after** loading.
4. Create the app user with host `'%'`: Render connects from the internet and its address isn't fixed.
   Use a long random password.
   ```sql
   CREATE USER 'mco2'@'%' IDENTIFIED BY '<long random password>';
   GRANT SELECT, INSERT, UPDATE, DELETE ON stadvdb.* TO 'mco2'@'%';
   ```
5. Firewall, only if `ufw status` says active: run `ufw allow 22/tcp` **first** (keeps SSH), then `ufw allow 3306/tcp`.
6. Test from a laptop **off the campus network** (Render is outside it too):
   `mysql -h 103.231.240.136 -P 61003 -u mco2 -p -e "SELECT COUNT(*) FROM stadvdb.SimplifiedPayment"`
   (then `-P 61004` and `-P 61005`). If it only works on campus or VPN, Render can't reach the databases:
   ask CCS to open those ports, or move the databases to a hosted MySQL and change the hosts in `render.yaml`.

Send the three `mco2` passwords to Marione privately, never in a group chat or git.

## 2. Put the code on GitHub (Marione)

Create an empty **private** repo on GitHub, then in this folder:

```
git init
git add .
git status
```

`git status` must **not** list `CCS Cloud Access/` or `.env` (the `.gitignore` excludes them). Then:

```
git commit -m "MCO2 web app"
git branch -M main
git remote add origin https://github.com/<team>/<repo>.git
git push -u origin main
```

## 3. Deploy to Render (Marione)

1. Sign in at [render.com](https://render.com) with GitHub and give Render access to the repo.
2. **New → Blueprint**, pick the repo. Render reads `render.yaml` and lists 3 web services plus the env
   group `mco2-db`. Click **Apply**.
3. **Env Groups → mco2-db**: add `SERVER0_PASSWORD`, `SERVER1_PASSWORD`, `SERVER2_PASSWORD` (the `mco2`
   passwords from Rachel) and save. Render env groups can't prompt for secrets, so this step is by hand.
   If the services don't redeploy on their own, open each one and use **Manual Deploy → Deploy latest commit**.
4. Each service page shows its URL, like `https://mco2-server0.onrender.com` (Render may add a suffix).
5. From now on, every `git push` to `main` redeploys all three.

## 4. Verify

- Open each service URL. All three node cards show row counts, and the node menu marks **this server** on
  the matching node.
- `https://<server0 URL>/api/health` shows all three nodes `"online": true`.
- Act as server1, add a store 1 payment, then open **Node inspector**: it shows on server0 and server1, not server2.
- **Reports → Node synchronization audit** says `CONSISTENT`.

## Free plan: things to know

- A service sleeps after **15 minutes** with no visits and takes about **a minute** to wake. Before the
  demo, open all three URLs and wait until each loads.
- Sleeping or restarting clears the in-memory recovery queue. Step 4 (failure and recovery) needs it moved
  into a database table.
- Render may suspend free services with unusually heavy outbound traffic, such as constant database calls.
  Normal use and test runs are fine; don't leave a script hammering the databases in a loop.
