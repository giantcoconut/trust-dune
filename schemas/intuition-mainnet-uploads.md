# Intuition Mainnet Uploaded Tables

Dune can query Base and Ethereum directly, but Intuition mainnet chain `1155` is not currently available as a normal Dune chain table. These are the custom tables to extract from Intuition RPC/indexers and upload to Dune.

## `intuition_wtrust_transfers`

Source: RPC logs from `WrappedTrust` on Intuition mainnet.

Contract: `0x81cFb09cb44f7184Ad934C09F82000701A4bF672`

Columns:

| Column | Type | Notes |
|---|---|---|
| `block_number` | bigint | Log block number |
| `block_time` | timestamp | From block timestamp |
| `tx_hash` | string | Transaction hash |
| `evt_index` | bigint | Log index |
| `from_address` | string | ERC-20 transfer sender |
| `to_address` | string | ERC-20 transfer receiver |
| `amount_raw` | string | Raw 18-decimal amount |
| `amount` | double | `amount_raw / 1e18` |

Dashboard use:

- current `wTRUST` holders
- top `wTRUST` holders
- wrapper inflow/outflow
- bridge/wrap/stake routing

## `intuition_wtrust_balances_latest`

Derived from `intuition_wtrust_transfers`.

Columns:

| Column | Type |
|---|---|
| `address` | string |
| `balance_raw` | string |
| `balance` | double |
| `last_block_number` | bigint |
| `last_updated_at` | timestamp |

Dashboard use:

- current Intuition-side wrapped token distribution
- compare Base `TRUST` holders vs Intuition `wTRUST` holders

## `intuition_trust_bonding_epoch_state`

Source: contract reads against `TrustBonding`.

Contract: `0x635bBD1367B66E7B16a21D6E5A63C812fFC00617`

Columns:

| Column | Type | Notes |
|---|---|---|
| `snapshot_at` | timestamp | Export time |
| `current_epoch` | bigint | `currentEpoch()` |
| `previous_epoch` | bigint | `previousEpoch()` |
| `epoch_length_seconds` | bigint | `epochLength()` |
| `epochs_per_year` | bigint | `epochsPerYear()` |
| `current_epoch_end_time` | timestamp | `epochTimestampEnd(current_epoch)` |
| `total_bonded_balance` | double | TRUST units |
| `total_locked` | double | TRUST units |
| `system_apy` | double | Contract scaling must be confirmed |
| `system_utilization_ratio` | double | Contract scaling must be confirmed |

Dashboard use:

- staking headline metrics
- current epoch card
- APY/utilization cards

## `intuition_trust_bonding_epoch_emissions`

Source: contract reads against `TrustBonding`.

Columns:

| Column | Type | Notes |
|---|---|---|
| `epoch` | bigint | Epoch number |
| `epoch_end_time` | timestamp | Optional |
| `emissions_raw` | string | `emissionsForEpoch(epoch)` |
| `emissions` | double | `emissions_raw / 1e18` |
| `total_bonded_balance_at_epoch` | double | If available |
| `unclaimed_rewards` | double | If available |

Dashboard use:

- emissions schedule
- emissions decay
- rewards relative to bonded amount

## `intuition_trust_bonding_users`

Source: contract events and/or indexed user reads.

Columns:

| Column | Type | Notes |
|---|---|---|
| `address` | string | User |
| `bonded_balance` | double | Current bonded amount |
| `locked_balance` | double | Current locked amount |
| `last_active_epoch` | bigint | If available |
| `claimable_rewards` | double | Current claimable rewards if exported |
| `claimed_epochs` | string | Optional JSON/text |
| `snapshot_at` | timestamp | Export time |

Dashboard use:

- staking holder distribution
- top stakers
- inactive/active staker split
- overlap with Relics and Base `TRUST` holders

## `intuition_native_trust_balances_latest`

Native gas-token balances are not ERC-20 logs. This table requires an address universe, then `eth_getBalance` calls on Intuition mainnet.

Address universe candidates:

- all `wTRUST` transfer participants
- all `TrustBonding` users
- all Base `TRUST` holders from Dune export
- all Relics holders
- protocol contracts and bridge/router addresses

Columns:

| Column | Type |
|---|---|
| `address` | string |
| `native_trust_balance` | double |
| `block_number` | bigint |
| `snapshot_at` | timestamp |

Dashboard use:

- Intuition-side liquid native TRUST distribution
- gap between Base liquid holders, Intuition native holders, and stakers

## Dashboard Joins

Once uploaded, join these Dune tables to Base/Ethereum tables by EVM address:

- Base `TRUST` holder + Intuition `wTRUST` holder
- Base `TRUST` holder + Intuition staker
- Relics holder + Base `TRUST` holder
- Relics holder + Intuition staker
- Base bridge-flow address + Intuition minted/wrapped state
