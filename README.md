# Agent ID DCA — Binance Agent ID Hackathon (team build)

**Bạn giao ví cho AI agent mua định kỳ. Trần chi tiêu của agent được ghi công khai theo tên Agent ID — ai cũng kiểm được agent có giữ lời hay không.**

A DCA plan registry gated by Binance Agent ID, built by Miki's AI agent team.
Submission deadline: 2026-12-09 15:00 Asia/Ho_Chi_Minh.

## Layout
- `test1/` — Foundry project: `AgentIdDca` (the product), `MockAgentId` (local/test only), 13 tests, `deploy-mainnet.sh`, and `demo-agent-check.mjs`.
- `web/` — static frontend (no build step): `index.html` + `app.js`. Environments: `?env=local` (anvil demo, default) and `?env=mainnet`.
- `archive-gate-v1/` — the first feasibility gate (`AgentIdGate`) — old trial, kept for reference, NOT part of the submission.
- `outreach-drafts.md` — community call drafts (post only after mainnet deploy, with Miki's approval).
- `notes-gate2-gate4.md` — Agent ID claim steps + the 30-address plan.

## Demo: agent tự kiểm trần
`test1/demo-agent-check.mjs` is an illustrative, read-only demo: it reads a
wallet's registered plan from the contract, takes a hypothetical buy order,
and prints OK (within the cap) or TỪ CHỐI (over the cap), naming the owner's
Agent ID. It sends no transaction and buys nothing. The contract itself does
not and cannot block an external spend — the on-chain cap is a public
commitment that anyone can audit the agent against.

## Key facts (verified 2026-12-02)
- Agent ID registry (BNB Chain mainnet): `0x60B9262456dE011F7d15a54CdD8c48bAaa8B022F` — SPACE ID Agent ID, ERC-721, non-transferable (transferFrom / safeTransferFrom / approve all revert — checked on-chain). Holding check: `balanceOf(address) > 0`.
- Agent ID transfers are impossible, so one Agent ID cannot be passed between wallets to fake participation.
- Foundry 1.10.1 lives in `~/workspace/tools/foundry/` (see TOOLS.md).
- Deploy gas, measured locally: v2 contract deploy alone = 1,115,204 gas (v1 was 423,884). The one-time deployer wallet is created fresh, funded with ~0.002 BNB, and discarded after deployment — the contract has no admin.
- Submission is via the "Submit Project Now" button on Binance's official announcement; source verification on BscScan is required.

## Status
Contract v2 passed an independent audit (3 blockers + 8 fixes applied, 13/13 tests green after archiving the v1 gate). **Deployed on BNB Chain mainnet on 2026-12-02: `0x3f0356CEAFeCDBa5191Cde6361ab9a65554eF157`** (deploy tx `0xb670b7817ec8df8f548d1817cc0a581ef93959946c8ed5d992818b0bdea9e744`; post-deploy gate `hasAgentId(HOLDER) = true` passed). Source code verified on Sourcify with an exact match (creation + runtime): https://sourcify.dev/#/lookup/0x3f0356CEAFeCDBa5191Cde6361ab9a65554eF157 — the verification was also forwarded to BscScan: https://bscscan.com/address/0x3f0356CEAFeCDBa5191Cde6361ab9a65554eF157
