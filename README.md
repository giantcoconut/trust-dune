# TRUST Token Dune Dashboard

Personal dashboard workspace for Intuition's `TRUST` token, bridge/staking/emissions context, and Relics ownership overlap.

This is intentionally **not** about atoms, triples, claims, or graph creation activity.

## Scope

The dashboard should answer token-holder and token-economics questions:

- Who holds `TRUST` on Base, and how concentrated is the holder base?
- How many holders are whales, mid-size holders, small holders, and dust holders?
- How much `TRUST` is moving on Base?
- How much `TRUST` appears to be bridged between Base and Intuition mainnet?
- How much `TRUST` / `wTRUST` is staked or locked on Intuition mainnet?
- What is the current epoch, epoch schedule, emissions per epoch, and reward context?
- Do Relics holders also hold or stake `TRUST`?

## Important Chain Split

| Surface | Chain | Dune status | Notes |
|---|---:|---|---|
| `TRUST` ERC-20 | Base `8453` | Native Dune tables | Best source for liquid ERC-20 holder analytics. |
| Native `TRUST` | Intuition mainnet `1155` | Not visible in Dune public chain list | Gas/native token on Intuition L3. Needs RPC, explorer, or custom upload. |
| `WrappedTrust` / `wTRUST` | Intuition mainnet `1155` | Not visible in Dune public chain list | ERC-20 wrapper used for staking/bonding analytics. Needs RPC log export or custom upload. |
| `TrustBonding` | Intuition mainnet `1155` | Not visible in Dune public chain list | Epochs, staking, locked/bonded balances, APY, reward eligibility. Needs RPC/contract reads or custom upload. |
| Relics NFT | Ethereum `1` | Native Dune tables | ERC-721 collection; can query holders from `nft.transfers`. |

## Confirmed Contracts

Official Intuition docs:

- Base `TRUST` ERC-20: `0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3`
- Intuition mainnet `WrappedTrust`: `0x81cFb09cb44f7184Ad934C09F82000701A4bF672`
- Intuition mainnet `TrustBonding`: `0x635bBD1367B66E7B16a21D6E5A63C812fFC00617`
- Intuition mainnet `SatelliteEmissionsController`: `0x73B8819f9b157BE42172E3866fB0Ba0d5fA0A5c6`
- Intuition mainnet `MultiVault`: `0x6E35cF57A41fA15eA0EaE9C33e751b01A784Fe7e`

Relics:

- Ethereum ERC-721: `0x7aB2F10CaC6E27971fa93A5D5470Bb84126Bb734`

## Emissions Facts

From Intuition docs:

- Initial emissions per epoch: about `2,884,615.3846 TRUST`
- Epoch length: `1,209,600` seconds, or two weeks
- Emissions start timestamp: `1762268400`
- Emissions reduction: `10%`
- Reduction cliff: every `26` epochs, roughly yearly
- New `TRUST` is minted on Base and released on Intuition mainnet through the emissions controller setup.

These should still be queried from contracts for live dashboard values.

## Dashboard Sections

1. **Base Holder Distribution**
   Current holders, top holders, whale buckets, Gini/HHI-style concentration, holder growth.

2. **Base Transfer Activity**
   Daily transfers, transfer volume, large transfers, mint/burn supply changes.

3. **Bridge Position**
   Base-side escrow/router balances and transfer flows, plus Intuition-side native/wrapped balances where available.

4. **Intuition Mainnet Staking**
   Total bonded, total locked, wTRUST holders, top wTRUST holders, lock/stake distribution.

5. **Epochs And Emissions**
   Current/previous epoch, epoch end date, emissions by epoch, system APY/utilization, unclaimed rewards.

6. **Relics Overlap**
   Relics holder count, Relics holder distribution, overlap with Base `TRUST` holders, overlap with Intuition staking addresses if uploaded.

## Files

- `queries/v0-live-base-trust-relics.sql` - first working Dune-native dashboard queries. Base `TRUST` and Ethereum Relics only.
- `queries/v0-dashboard-layout.md` - suggested Dune dashboard layout for v0.
- `queries/base-trust-and-relics.sql` - Dune-native SQL for Base `TRUST` and Ethereum Relics.
- `schemas/intuition-mainnet-uploads.md` - uploaded-table design for Intuition mainnet staking and wTRUST data.
- `scripts/export-intuition-token-state.mjs` - Intuition mainnet extractor for `wTRUST`, native `TRUST` balances, and TrustBonding epoch/staking state.

## Working v0

Start with `queries/v0-live-base-trust-relics.sql`.

This version uses only live Dune-indexed tables:

- `balances.erc20_latest`
- `tokens.transfers`
- `nft.transfers`

Create one Dune query per section in that SQL file, then arrange the dashboard using `queries/v0-dashboard-layout.md`.

## First Extractor Run

Install dependencies once:

```powershell
npm install
```

Run a small smoke export first:

```powershell
$env:FROM_BLOCK="0"
$env:TO_BLOCK="1000"
npm run export:intuition
```

The default extractor endpoint is Blockscout's RPC proxy:

```text
https://explorer.intuition.systems/api/eth-rpc
```

The official public RPC sometimes returns `Bandwidth limit exceeded` for analytics-style reads. If needed, override the endpoint:

```powershell
$env:INTUITION_RPC_URL="https://..."
npm run export:intuition
```

Then remove `TO_BLOCK` for a full export:

```powershell
Remove-Item Env:\TO_BLOCK
npm run export:intuition
```

The extractor writes:

- `data/intuition_wtrust_transfers.csv`
- `data/intuition_wtrust_balances_latest.csv`
- `data/intuition_native_trust_balances_latest.csv`
- `data/intuition_trust_bonding_epoch_state.csv`
- `data/intuition_trust_bonding_epoch_emissions.csv`
- `data/intuition_wtrust_metadata.csv`

## Notes

The hard part is not Base or Relics; Dune can query those directly. The hard part is Intuition chain `1155`, because staking and most protocol-native token state live there. For that, use a custom extractor and upload CSVs to Dune, or wait for Dune to support Intuition mainnet directly.
