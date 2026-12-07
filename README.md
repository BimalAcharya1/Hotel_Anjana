# Anjana Hotel — Operations & Administration Suite (v2)

A hotel operations system built with **React (Vite)**, **Node.js / Express**, **PostgreSQL** and **Socket.IO** (live updates and WebRTC call signalling).

Version 2 adds a public hotel website (guest browsing, no-login booking requests, gallery/video thumbnails, social links and moderated reviews) alongside secure staff authentication, role-based access control, and full administration: staff accounts, rooms and rates, the menu, reservation lifecycle (edit, check-in, check-out, cancel), payments and invoices, room-service orders, staff tasks, hotel settings, reports, and an audit trail.

> This is a strong foundation for a real property, not a certified PMS. Before handling real guests or payments, complete the checklist in **Going to production** below.

---

## 1. Features

| Area | What staff can do | Roles |
|---|---|---|
| Sign-in & security | Email/password sign-in, lockout after 5 failures, rate-limited login, forced password change, self-service password change, session management | Everyone |
| Staff accounts | Create accounts (temporary password), change role, activate / deactivate, unlock, reset password | Owner |
| Rooms | Add, edit (number, type, floor, capacity, nightly rate), delete (rooms with history are protected), change housekeeping status | Owner, Manager (manage); Owner, Manager, Reception, Housekeeping (status) |
| Reservations | Create (confirmed or pending), edit dates/room/party/guest, confirm, check in, check out (early departure supported), cancel. Overlap-safe and capacity-checked | Owner, Manager, Reception (write); Accountant (read) |
| Dining & room service | Order from the menu (prices come from the database), charge to an in-house guest, move orders through received → preparing → served | Owner, Manager, Reception, Restaurant |
| Menu admin | Add items, edit prices, archive / restore | Owner, Manager, Restaurant |
| Billing | Folio with room nights, food, tax and payments; record payments (card numbers are refused); generate numbered invoices | Owner, Manager, Reception, Accountant |
| Staff tasks | Assign to a colleague (or a name), set due time, track open → in progress → done | Assign: Owner, Manager, Reception; update: all |
| Live Desk | See who is online; audio/video calls between staff browsers | Everyone |
| Hotel settings | Hotel name, currency, tax rate, check-in / check-out times | Owner, Manager edit; all read |
| Public website | Homepage, hotel description, contact details, social links, gallery images/video thumbnails | Public read; Owner, Manager edit |
| Guest reservations | Check room availability and send a booking request without an account; requests enter staff reservations as pending | Public request; staff confirm/manage |
| Guest reviews | Visitors submit ratings and reviews; admin approves/rejects/deletes | Public submit/read approved; Owner, Manager moderate |
| Reports | Daily collections, payment methods, bookings created | Owner, Manager, Accountant |
| Audit log | Who changed what and when (passwords are never logged) | Owner, Manager |

### Roles at a glance

- **Owner** — full control, including staff accounts.
- **Manager** — operations, rooms, menu, settings, reports and audit (not staff accounts).
- **Reception** — reservations, check-in/out, rooms status, billing, orders, task assignment.
- **Restaurant** — dining orders and menu.
- **Housekeeping** — room status and tasks.
- **Accountant** — billing, payments and reports (read-only on bookings).

Permissions are defined once in `server/src/permissions.js`. The API enforces them on every request; the React app only uses them to show or hide menus.

---

## 2. Security design

- **Passwords:** bcrypt (cost 12). Minimum 10 characters with a letter and a number. Passwords are never logged or returned.
- **Access tokens:** short-lived JWT (15 minutes) kept **in memory** in the browser, never in localStorage.
- **Refresh tokens:** random 48-byte values in an **httpOnly, SameSite=Strict** cookie scoped to `/api/auth`. Only a SHA-256 hash is stored in the database. Each refresh rotates the token.
- **Reuse detection:** presenting an already-rotated refresh token (a sign of theft) ends every session for that account.
- **Revocation:** deactivating an account or resetting a password signs it out everywhere. Deactivated accounts lose access on their very next request, because each request re-reads the account.
- **Lockout:** 5 failed sign-ins lock the account for 15 minutes. Owners can unlock it.
- **Rate limiting:** 20 sign-in attempts per 15 minutes per IP (configurable).
- **Enumeration resistance:** unknown emails and wrong passwords give the same message and similar timing.
- **Safeguards:** you cannot demote or deactivate yourself, and at least one active owner must remain.
- **Input validation** with zod on every endpoint. Prices are always read from the database. Card-number-like payment references are rejected.
- **Headers and transport:** Helmet, CORS limited to `CLIENT_URL`, 2 MB JSON request limit, secure cookies in production.
- **Live connections:** Socket.IO requires a valid access token, and only signed-in staff receive events or can relay calls.
- **Audit trail:** every mutation writes to `audit_logs`.

---

## 3. Requirements

- Node.js 20 or newer
- PostgreSQL 14 or newer
- npm

---

## 4. Setup
copy .env.example .env
node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"
npm install
npm run create-admin
npm run dev
### 4.1 Database

```bash
psql -U postgres -c "CREATE DATABASE anjana_hotel;"
psql -U postgres -d anjana_hotel -f database/hotel.sql
```

`hotel.sql` is **idempotent**. It creates new tables and adds missing columns to the existing starter schema, so it upgrades an existing database without losing data. It is also safe to run again. The Windows setup script now reapplies this schema on every run so new public-website tables are added to existing databases.

### 4.2 Backend

```bash
cd server
cp .env.example .env
```

Edit `.env`:

- `DATABASE_URL` — your PostgreSQL connection string.
- `JWT_ACCESS_SECRET` — **required**, at least 32 random characters. Generate one with:
  ```bash
  node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"
  ```

```bash
npm install
npm run create-admin     # creates the first Owner account (prompts for name, email, password)
npm run dev              # API on http://localhost:5000
```

`create-admin` can also run non-interactively: `ADMIN_EMAIL=... ADMIN_NAME=... ADMIN_PASSWORD=... npm run create-admin`.

### 4.3 Frontend and public website

```bash
cd client
npm install
npm run dev              # http://localhost:5173
```

Open `http://localhost:5173` to view the public hotel website. Visitors can browse rooms and services, submit booking requests without registering, and submit reviews. For staff operations, choose **Staff Login** in the top bar or open `http://localhost:5173/?staff=1`. Sign in with the Owner account you created. Then open **Website Content** to edit the hotel profile, contact details, social links, gallery thumbnails and video links. Use **Staff Access** to add your team. Each new person receives a temporary password and must choose their own at first sign-in.

---

### 4.4 Windows quick setup

Run `setup.bat` from the project folder. It checks Node.js and PostgreSQL, applies the idempotent SQL schema (including the public website tables), creates local environment files, installs dependencies and seeds a temporary Owner login. The seeded Owner must change the password at first sign-in. The public homepage opens at `http://localhost:5173`; staff can use the **Staff Login** link.

## 5. Running the tests

The test suite runs real HTTP requests against a running API and a live database.

```bash
cd server
# Terminal 1 — start the API with a higher login limit so the tests are not throttled
LOGIN_RATE_LIMIT=1000 npm run dev

# Terminal 2
TEST_OWNER_EMAIL=you@hotel.com TEST_OWNER_PASSWORD='your-password' npm test
```

The tests create their own staff accounts, room and bookings with unique names, so they can be re-run.

---

## 6. API overview

All endpoints are under `/api`. Send the access token as `Authorization: Bearer <token>`. Responses use the database column names (snake_case) for records and camelCase for request bodies.

| Method & path | Purpose |
|---|---|
| `GET /health` | Health check |
| `POST /auth/login` · `POST /auth/refresh` · `POST /auth/logout` | Sign in, rotate session, sign out |
| `GET /auth/me` · `POST /auth/change-password` | Current user, change password |
| `GET/POST /users` · `PATCH /users/:id` · `POST /users/:id/reset-password` | Staff accounts (owner) |
| `GET/POST /rooms` · `PATCH/DELETE /rooms/:id` · `PATCH /rooms/:id/status` | Rooms |
| `GET /bookings` · `POST /bookings` · `PATCH /bookings/:id` · `POST /bookings/:id/transition` | Reservations; transition body `{ "action": "confirm" \| "cancel" \| "check_in" \| "check_out" }` |
| `GET /billing/:bookingId/folio` · `POST /billing/:bookingId/payments` | Folio and payments |
| `GET/POST /billing/:bookingId/invoices` | Invoices |
| `GET /menu` · `GET /menu/all` · `POST /menu` · `PATCH /menu/:id` | Menu |
| `GET /orders` · `POST /orders` · `PATCH /orders/:id/status` | Room service and dining |
| `GET /tasks` · `GET /tasks/assignees` · `POST /tasks` · `PATCH /tasks/:id` · `DELETE /tasks/:id` | Staff tasks |
| `GET /dashboard` | Overview figures |
| `GET/PATCH /settings` | Hotel settings |
| `GET /reports?days=30` | Reports |
| `GET /audit?entity=&limit=` | Audit trail |
| `GET /public/site` · `GET /public/availability` | Public hotel details, rooms, dining menu and date-based availability |
| `POST /public/bookings` | Visitor booking request without login (created as pending) |
| `GET/POST /public/reviews` | Published reviews and visitor review submissions |
| `GET/PATCH /public/admin/content` | Website content management (owner/manager) |
| `POST/PATCH/DELETE /public/admin/media` | Gallery and video thumbnail management |
| `PATCH/DELETE /public/admin/reviews/:id` | Review moderation |

Changes from v1: `POST /api/bills/:bookingId` is replaced by `POST /api/billing/:bookingId/invoices`, and the folio moved to `/api/billing/:bookingId/folio`.

---

## 7. Project layout

```
database/hotel.sql            schema + seed (idempotent)
server/
  src/index.js                app wiring, security middleware
  src/config.js               environment and startup checks
  src/permissions.js          role → permission matrix
  src/middleware/             authentication, validation, errors
  src/services/               passwords, sessions/tokens, audit, billing helpers
  src/routes/                 one router per domain
  src/realtime.js             Socket.IO (auth, presence, call signalling)
  src/scripts/create-admin.js first owner account
  tests/api.test.js           end-to-end API tests
client/
  src/lib/api.js              HTTP client with silent token refresh
  src/lib/auth.jsx            session context
  src/pages/                  PublicWebsite, WebsiteContent, Auth, Operations, Service, Administration
  src/App.jsx                 navigation, data loading, live updates
```

---

## 8. Going to production

Before real guest or payment use, at minimum:

1. **HTTPS everywhere.** Set `NODE_ENV=production` (this turns on secure cookies) and `TRUST_PROXY=true` only behind your reverse proxy.
2. **TURN server** for reliable WebRTC calls across restrictive networks. Add it to `ICE_SERVERS` in `client/src/pages/Service.jsx`.
3. **Backups**, tested restores, and retention rules for `audit_logs` and personal data.
4. **Privacy and legal review** of guest data (identity documents, phone numbers) and of the data-retention policy.
5. **Payment-gateway integration.** The system records payments made elsewhere. It must never store full card numbers. Use a PCI-compliant provider.
6. **Monitoring**, rate limits at the proxy, and a dependency update routine (`npm audit`).
7. **Automated tests in CI**, and migrations managed by a tool such as node-pg-migrate once the schema grows.

Other planned improvements: seasonal rates and room-type pricing, a housekeeping board, deposits, discounts, two-factor authentication for owners, and a password-reset email flow.
