# TRUST + Relics Dashboard v0 Layout

Build this first with Dune-native data only. Do not use CSV uploads in v0.

## Row 1: Headline Cards

- Query 01: TRUST Holder Overview
  - Big number: `holders`
  - Big number: `total_trust_held`
  - Big number: `holders_10k_plus`
- Query 07: Relics Holder Overview
  - Big number: `relic_holders`
  - Big number: `relic_supply`
- Query 11: Relics / TRUST Overlap Summary
  - Big number: `overlap_rate`

## Row 2: TRUST Holders

- Query 02: TRUST Holder Buckets
  - Bar chart: `bucket` vs `holders`
  - Bar chart or pie: `bucket` vs `trust_balance`
- Query 03: Top TRUST Holders
  - Table

## Row 3: TRUST Movement

- Query 04: Daily TRUST Transfer Activity
  - Line chart: `block_date` vs `trust_volume`
  - Bar chart: `block_date` vs `transfers`
- Query 05: Largest TRUST Transfers
  - Table
- Query 06: TRUST Mint And Burn
  - Line chart: `block_date` vs `cumulative_minted_minus_burned`

## Row 4: Relics

- Query 08: Top Relics Holders
  - Table
- Query 09: Daily Relics Transfer Activity
  - Bar chart: `block_date` vs `transfers`

## Row 5: Overlap

- Query 10: Relics Holder Overlap With Base TRUST
  - Table sorted by `trust_balance`

## v1 Adds Intuition Mainnet

Add uploaded snapshot tables for:

- Intuition `wTRUST` holders
- native `TRUST` balances
- TrustBonding total locked/bonded
- epochs and emissions
- Relics overlap with stakers
