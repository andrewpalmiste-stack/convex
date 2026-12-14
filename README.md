# Jet Ski Crash server starter

Phoenix/Elixir WebSocket starter with Valkey-backed connection heartbeats and a
PostgreSQL double-entry ledger. It is not a complete crash game and has not
been benchmarked for 40,000 concurrent connections.

## Run locally

Requires Elixir 1.14+ and OTP 25+.

```sh
docker compose up -d postgres valkey
mix deps.get
mix ecto.setup
mix phx.server
```

The HTTP endpoints are `/health` (process liveness) and `/ready` (Valkey
connectivity). Phoenix Channels connect at `/socket` with a signed tenant token
and join `tenant:<tenant_id>:room:<room_id>`. Tokens use the Phoenix token salt
`tenant-socket`, must be issued by trusted server-side code, and expire after
15 minutes. Trusted issuers can create one with
`Phoenix.Token.sign(JetSkiCrashWeb.Endpoint, "tenant-socket", %{"tenant_id" => tenant_id})`.
Use one tenant ID per white-label operator/brand; the aggregator routes traffic
but must not supply tenant identity from an untrusted client field.
Clients should send the `"heartbeat"` event at least every 10 seconds; each
connection's tenant-scoped Valkey key expires after 45 seconds if it stops
refreshing.

Run the ledger tests with `MIX_ENV=test mix test`; PostgreSQL must be running.

For production, set `SECRET_KEY_BASE`, `VALKEY_URL`, and optionally `PORT`.
Use TLS at the edge. Socket authentication establishes tenant scope; player
identity and per-player authorization still need to be added before exposing
wallet or gameplay operations.

## Ledger

`JetSkiCrash.Ledger` stores tenant-scoped accounts, idempotent transfers, and
immutable, balanced debit/credit entries in PostgreSQL. Amounts are integer minor units
(for example, cents); every transfer must use the same three-letter currency
for both accounts. Tenant IDs must come from the verified tenant token, never
from an untrusted request field. Database composite foreign keys prevent
cross-tenant transfers. The account balance is a transactionally updated cache,
while ledger entries are the audit record. Use
`JetSkiCrash.Ledger.create_account/1`, `transfer/1`, and
`record_external_credit/1` from trusted server-side code only. External credits
debit a per-currency clearing account and must only be posted after the caller
has authenticated and reconciled the payment provider's event.

This is the accounting core, not a payment integration: it does not connect to
a payment provider, verify provider events, process withdrawals, place bets, or
authenticate players. `record_external_credit/1` only posts a ledger entry; do
not call it until the provider event has been authenticated and reconciled.
Add authorization, reconciliation, operational controls, and
jurisdiction-specific compliance before handling real funds.

`JetSkiCrash.Audit.record_jackpot_event/1` persists immutable, tenant-scoped
jackpot audit events with unique correlation IDs and emits a telemetry signal
after insertion. It is an audit/telemetry primitive; jackpot rules, draws, and
payout orchestration are not implemented yet. Do not put secrets, payment data,
or unnecessary player information in event metadata.

## Provably fair crash result

`JetSkiCrash.Game.Fairness` generates a 256-bit server seed, publishes its
SHA-256 commitment before a round, and deterministically derives a crash
multiplier in basis points from the revealed seed, tenant, round, client seed,
and nonce. `verify_round/1` checks both the commitment and result. The
algorithm is versioned (`jet_ski_crash_v1`), uses integer math, applies a
1% mathematical edge, and caps results at 10,000x. Keep the server seed secret
until the round is irrevocably closed, then publish the proof for independent
verification. This module does not yet orchestrate or persist game rounds.

## Scaling notes

- Run multiple Phoenix nodes behind a WebSocket-capable load balancer. Configure
  Erlang node discovery and distributed Phoenix PubSub for cross-node room
  broadcasts.
- Heartbeats are ephemeral TTL keys only. Do not treat Valkey presence or client
  heartbeats as authoritative game state, bets, balances, or round outcomes.
- Keep each crash round authoritative in a single owner process/partition and
  make state transitions idempotent and durable before adding wagering.
- 40,000 concurrent players is a capacity target, not a guarantee. Establish
  expected message frequency and fan-out, then load-test realistic joins,
  heartbeats, broadcasts, reconnects, and Valkey failover across the full
  deployment. Monitor scheduler utilization, mailbox growth, socket counts,
  Valkey latency, and dropped connections.
