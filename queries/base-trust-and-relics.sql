-- TRUST Token + Relics DuneSQL templates.
--
-- Directly queryable on Dune today:
-- - Base TRUST ERC-20 via balances/tokens tables.
-- - Ethereum Relics ERC-721 via nft.transfers.
--
-- Constants:
-- Base TRUST ERC-20: 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
-- Ethereum Relics ERC-721: 0x7aB2F10CaC6E27971fa93A5D5470Bb84126Bb734

-- 1. Current Base TRUST holder overview
select
  count(*) as holders,
  sum(balance) as total_trust,
  approx_percentile(balance, 0.5) as median_balance,
  avg(balance) as avg_balance,
  max(balance) as largest_holder_balance
from balances.erc20_latest
where blockchain = 'base'
  and token_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
  and balance > 0;

-- 2. Base TRUST holder size buckets
with holders as (
  select
    address,
    balance
  from balances.erc20_latest
  where blockchain = 'base'
    and token_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
    and balance > 0
)
select
  case
    when balance >= 1000000 then '1M+'
    when balance >= 100000 then '100K-1M'
    when balance >= 10000 then '10K-100K'
    when balance >= 1000 then '1K-10K'
    when balance >= 100 then '100-1K'
    when balance >= 1 then '1-100'
    else '<1'
  end as holder_bucket,
  count(*) as holders,
  sum(balance) as trust_held,
  sum(balance) / sum(sum(balance)) over () as supply_share
from holders
group by 1
order by
  case holder_bucket
    when '1M+' then 1
    when '100K-1M' then 2
    when '10K-100K' then 3
    when '1K-10K' then 4
    when '100-1K' then 5
    when '1-100' then 6
    else 7
  end;

-- 3. Top Base TRUST holders
select
  b.address,
  coalesce(l.name, cast(b.address as varchar)) as label,
  b.balance,
  b.balance_usd
from balances.erc20_latest b
left join labels.addresses l
  on l.blockchain = 'base'
  and l.address = b.address
where b.blockchain = 'base'
  and b.token_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
  and b.balance > 0
order by b.balance desc
limit 100;

-- 4. Daily Base TRUST transfers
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
group by 1
order by 1;

-- 5. Largest Base TRUST transfers
select
  block_time,
  tx_hash,
  "from",
  "to",
  amount,
  amount_usd
from tokens.transfers
where blockchain = 'base'
  and contract_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
order by amount desc
limit 100;

-- 6. Base TRUST mint/burn supply changes
with supply_changes as (
  select
    block_time,
    block_date,
    amount as amount_delta
  from tokens.transfers
  where blockchain = 'base'
    and contract_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
    and "from" = 0x0000000000000000000000000000000000000000

  union all

  select
    block_time,
    block_date,
    -amount as amount_delta
  from tokens.transfers
  where blockchain = 'base'
    and contract_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
    and "to" = 0x0000000000000000000000000000000000000000
),
daily as (
  select
    block_date,
    sum(amount_delta) as net_supply_delta
  from supply_changes
  group by 1
)
select
  block_date,
  net_supply_delta,
  sum(net_supply_delta) over (order by block_date) as cumulative_supply
from daily
order by block_date;

-- 7. Relics current holders from Ethereum NFT transfers
with latest_owner_by_token as (
  select
    token_id,
    max_by("to", block_time) as owner
  from nft.transfers
  where blockchain = 'ethereum'
    and contract_address = 0x7aB2F10CaC6E27971fa93A5D5470Bb84126Bb734
  group by 1
),
holders as (
  select
    owner,
    count(*) as relics
  from latest_owner_by_token
  where owner <> 0x0000000000000000000000000000000000000000
  group by 1
)
select
  count(*) as relic_holders,
  sum(relics) as relic_supply,
  approx_percentile(relics, 0.5) as median_relics_per_holder,
  max(relics) as max_relics_by_one_holder
from holders;

-- 8. Top Relics holders
with latest_owner_by_token as (
  select
    token_id,
    max_by("to", block_time) as owner
  from nft.transfers
  where blockchain = 'ethereum'
    and contract_address = 0x7aB2F10CaC6E27971fa93A5D5470Bb84126Bb734
  group by 1
)
select
  owner,
  count(*) as relics
from latest_owner_by_token
where owner <> 0x0000000000000000000000000000000000000000
group by 1
order by relics desc
limit 100;

-- 9. Relics holders who also hold Base TRUST
with latest_owner_by_token as (
  select
    token_id,
    max_by("to", block_time) as owner
  from nft.transfers
  where blockchain = 'ethereum'
    and contract_address = 0x7aB2F10CaC6E27971fa93A5D5470Bb84126Bb734
  group by 1
),
relic_holders as (
  select
    owner as address,
    count(*) as relics
  from latest_owner_by_token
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
join trust_holders t on t.address = r.address
order by t.trust_balance desc;

-- 10. Relics holder overlap summary
with latest_owner_by_token as (
  select
    token_id,
    max_by("to", block_time) as owner
  from nft.transfers
  where blockchain = 'ethereum'
    and contract_address = 0x7aB2F10CaC6E27971fa93A5D5470Bb84126Bb734
  group by 1
),
relic_holders as (
  select owner as address
  from latest_owner_by_token
  where owner <> 0x0000000000000000000000000000000000000000
  group by 1
),
trust_holders as (
  select address, balance
  from balances.erc20_latest
  where blockchain = 'base'
    and token_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
    and balance > 0
)
select
  count(*) as relic_holders,
  count(t.address) as relic_holders_with_base_trust,
  count(t.address) * 1.0 / count(*) as relic_holder_trust_overlap_rate,
  sum(coalesce(t.balance, 0)) as trust_held_by_relic_holders
from relic_holders r
left join trust_holders t on t.address = r.address;

-- 11. Bridge flow placeholder
-- Fill this CTE with verified Base-side bridge/router/escrow addresses once confirmed.
-- This will estimate Base TRUST moving into/out of bridge infrastructure.
with bridge_addresses(address, label) as (
  values
    (0x0000000000000000000000000000000000000000, 'replace_with_verified_bridge_address')
)
select
  date_trunc('day', t.block_time) as day,
  b.label,
  sum(case when t."to" = b.address then t.amount else 0 end) as trust_into_bridge,
  sum(case when t."from" = b.address then t.amount else 0 end) as trust_out_of_bridge,
  sum(case when t."to" = b.address then t.amount else -t.amount end) as net_bridge_flow
from tokens.transfers t
join bridge_addresses b
  on t."to" = b.address
  or t."from" = b.address
where t.blockchain = 'base'
  and t.contract_address = 0x6cd905dF2Ed214b22e0d48FF17CD4200C1C6d8A3
group by 1, 2
order by 1;
