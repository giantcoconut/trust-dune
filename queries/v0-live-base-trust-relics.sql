-- TRUST + Relics Dashboard v0
-- Live Dune-indexed data only. No CSV uploads.
--
-- Coverage:
-- - Base TRUST ERC-20 holders and transfers
-- - Ethereum Relics ERC-721 holders and transfers
-- - Cross-chain address overlap between Relics holders and Base TRUST holders
--
-- Constants:
-- Base TRUST:     0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
-- Ethereum Relics: 0x7aB2F10CaC6E27971fa93A5D5470Bb84126Bb734

-- Query 01: TRUST Holder Overview
select
  count(*) as holders,
  sum(balance) as total_trust_held,
  approx_percentile(balance, 0.5) as median_balance,
  avg(balance) as average_balance,
  max(balance) as largest_balance,
  sum(case when balance >= 1000000 then 1 else 0 end) as holders_1m_plus,
  sum(case when balance >= 100000 then 1 else 0 end) as holders_100k_plus,
  sum(case when balance >= 10000 then 1 else 0 end) as holders_10k_plus
from balances.erc20_latest
where blockchain = 'base'
  and token_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
  and balance > 0;

-- Query 02: TRUST Holder Buckets
with holders as (
  select
    address,
    balance
  from balances.erc20_latest
  where blockchain = 'base'
    and token_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
    and balance > 0
),
bucketed as (
  select
    address,
    balance,
    case
      when balance >= 1000000 then '1M+'
      when balance >= 100000 then '100K-1M'
      when balance >= 10000 then '10K-100K'
      when balance >= 1000 then '1K-10K'
      when balance >= 100 then '100-1K'
      when balance >= 1 then '1-100'
      else '<1'
    end as bucket,
    case
      when balance >= 1000000 then 1
      when balance >= 100000 then 2
      when balance >= 10000 then 3
      when balance >= 1000 then 4
      when balance >= 100 then 5
      when balance >= 1 then 6
      else 7
    end as bucket_sort
  from holders
)
select
  bucket,
  count(*) as holders,
  sum(balance) as trust_balance,
  sum(balance) / sum(sum(balance)) over () as share_of_base_trust
from bucketed
group by 1, bucket_sort
order by bucket_sort;

-- Query 03: Top TRUST Holders
select
  address,
  balance as trust_balance,
  balance_usd,
  balance / sum(balance) over () as share_of_base_trust
from balances.erc20_latest
where blockchain = 'base'
  and token_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
  and balance > 0
order by balance desc
limit 100;

-- Query 04: Daily TRUST Transfer Activity
select
  block_date,
  count(*) as transfers,
  count(distinct "from") as senders,
  count(distinct "to") as receivers,
  sum(amount) as trust_volume,
  sum(amount_usd) as trust_volume_usd
from tokens.transfers
where blockchain = 'base'
  and contract_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
  and block_date >= current_date - interval '90' day
group by 1
order by 1;

-- Query 05: Largest TRUST Transfers
select
  block_time,
  tx_hash,
  "from",
  "to",
  amount as trust_amount,
  amount_usd
from tokens.transfers
where blockchain = 'base'
  and contract_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
  and block_date >= current_date - interval '90' day
order by amount desc
limit 100;

-- Query 06: TRUST Mint And Burn
with deltas as (
  select
    block_date,
    amount as trust_delta
  from tokens.transfers
  where blockchain = 'base'
    and contract_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
    and "from" = 0x0000000000000000000000000000000000000000

  union all

  select
    block_date,
    -amount as trust_delta
  from tokens.transfers
  where blockchain = 'base'
    and contract_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
    and "to" = 0x0000000000000000000000000000000000000000
),
daily as (
  select
    block_date,
    sum(trust_delta) as net_supply_change
  from deltas
  group by 1
)
select
  block_date,
  net_supply_change,
  sum(net_supply_change) over (order by block_date) as cumulative_minted_minus_burned
from daily
order by block_date;

-- Query 07: Relics Holder Overview
with latest_owner as (
  select
    token_id,
    max_by("to", block_number * 1000000 + evt_index) as owner
  from nft.transfers
  where blockchain = 'ethereum'
    and contract_address = 0x7aB2F10CaC6E27971fa93A5D5470Bb84126Bb734
    and lower(token_standard) = 'erc721'
  group by 1
),
holders as (
  select
    owner,
    count(*) as relics
  from latest_owner
  where owner <> 0x0000000000000000000000000000000000000000
  group by 1
)
select
  count(*) as relic_holders,
  sum(relics) as relic_supply,
  approx_percentile(relics, 0.5) as median_relics_per_holder,
  avg(relics) as average_relics_per_holder,
  max(relics) as largest_relic_holder_balance
from holders;

-- Query 08: Top Relics Holders
with latest_owner as (
  select
    token_id,
    max_by("to", block_number * 1000000 + evt_index) as owner
  from nft.transfers
  where blockchain = 'ethereum'
    and contract_address = 0x7aB2F10CaC6E27971fa93A5D5470Bb84126Bb734
    and lower(token_standard) = 'erc721'
  group by 1
)
select
  owner,
  count(*) as relics
from latest_owner
where owner <> 0x0000000000000000000000000000000000000000
group by 1
order by relics desc
limit 100;

-- Query 09: Daily Relics Transfer Activity
select
  block_date,
  count(*) as transfers,
  count(distinct "from") as senders,
  count(distinct "to") as receivers,
  count(distinct token_id) as unique_relics_moved
from nft.transfers
where blockchain = 'ethereum'
  and contract_address = 0x7aB2F10CaC6E27971fa93A5D5470Bb84126Bb734
  and lower(token_standard) = 'erc721'
  and block_date >= current_date - interval '180' day
group by 1
order by 1;

-- Query 10: Relics Holder Overlap With Base TRUST
with latest_owner as (
  select
    token_id,
    max_by("to", block_number * 1000000 + evt_index) as owner
  from nft.transfers
  where blockchain = 'ethereum'
    and contract_address = 0x7aB2F10CaC6E27971fa93A5D5470Bb84126Bb734
    and lower(token_standard) = 'erc721'
  group by 1
),
relic_holders as (
  select
    owner as address,
    count(*) as relics
  from latest_owner
  where owner <> 0x0000000000000000000000000000000000000000
  group by 1
),
trust_holders as (
  select
    address,
    balance as trust_balance,
    balance_usd as trust_balance_usd
  from balances.erc20_latest
  where blockchain = 'base'
    and token_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
    and balance > 0
)
select
  r.address,
  r.relics,
  t.trust_balance,
  t.trust_balance_usd
from relic_holders r
join trust_holders t
  on t.address = r.address
order by t.trust_balance desc;

-- Query 11: Relics / TRUST Overlap Summary
with latest_owner as (
  select
    token_id,
    max_by("to", block_number * 1000000 + evt_index) as owner
  from nft.transfers
  where blockchain = 'ethereum'
    and contract_address = 0x7aB2F10CaC6E27971fa93A5D5470Bb84126Bb734
    and lower(token_standard) = 'erc721'
  group by 1
),
relic_holders as (
  select owner as address
  from latest_owner
  where owner <> 0x0000000000000000000000000000000000000000
  group by 1
),
trust_holders as (
  select
    address,
    balance as trust_balance
  from balances.erc20_latest
  where blockchain = 'base'
    and token_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
    and balance > 0
)
select
  count(*) as relic_holders,
  count(t.address) as relic_holders_with_base_trust,
  count(t.address) * 1.0 / count(*) as overlap_rate,
  sum(coalesce(t.trust_balance, 0)) as trust_held_by_relic_holders
from relic_holders r
left join trust_holders t
  on t.address = r.address;
