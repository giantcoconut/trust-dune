#!/usr/bin/env node
import { mkdir, writeFile } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  createPublicClient,
  defineChain,
  formatEther,
  http,
  parseAbi,
} from 'viem';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const OUT_DIR = resolve(process.env.OUT_DIR || join(ROOT, 'data'));

const RPC_URL = process.env.INTUITION_RPC_URL || 'https://explorer.intuition.systems/api/eth-rpc';
const FROM_BLOCK = BigInt(process.env.FROM_BLOCK || 0);
const TO_BLOCK = process.env.TO_BLOCK ? BigInt(process.env.TO_BLOCK) : undefined;
const LOG_CHUNK_SIZE = BigInt(process.env.LOG_CHUNK_SIZE || 25000);
const MAX_NATIVE_BALANCE_ADDRESSES = Number(process.env.MAX_NATIVE_BALANCE_ADDRESSES || 5000);
const EMISSION_EPOCH_LOOKBACK = BigInt(process.env.EMISSION_EPOCH_LOOKBACK || 12);

const WRAPPED_TRUST = '0x81cFb09cb44f7184Ad934C09F82000701A4bF672';
const TRUST_BONDING = '0x635bBD1367B66E7B16a21D6E5A63C812fFC00617';

const ZERO = '0x0000000000000000000000000000000000000000';

const intuitionMainnet = defineChain({
  id: 1155,
  name: 'Intuition',
  nativeCurrency: { decimals: 18, name: 'Intuition', symbol: 'TRUST' },
  rpcUrls: { default: { http: [RPC_URL] } },
  blockExplorers: { default: { name: 'Intuition Explorer', url: 'https://explorer.intuition.systems' } },
});

const client = createPublicClient({
  chain: intuitionMainnet,
  transport: http(RPC_URL),
});

const erc20Abi = parseAbi([
  'event Transfer(address indexed from, address indexed to, uint256 value)',
  'function totalSupply() view returns (uint256)',
  'function balanceOf(address) view returns (uint256)',
  'function decimals() view returns (uint8)',
  'function symbol() view returns (string)',
  'function name() view returns (string)',
]);

const trustBondingAbi = parseAbi([
  'function currentEpoch() view returns (uint256)',
  'function previousEpoch() view returns (uint256)',
  'function epochLength() view returns (uint256)',
  'function epochsPerYear() view returns (uint256)',
  'function epochTimestampEnd(uint256 epoch) view returns (uint256)',
  'function totalBondedBalance() view returns (uint256)',
  'function totalBondedBalanceAtEpochEnd(uint256 epoch) view returns (uint256)',
  'function totalLocked() view returns (uint256)',
  'function getSystemApy() view returns (uint256)',
  'function getSystemUtilizationRatio() view returns (uint256)',
  'function emissionsForEpoch(uint256 epoch) view returns (uint256)',
  'function getUnclaimedRewardsForEpoch(uint256 epoch) view returns (uint256)',
]);

await mkdir(OUT_DIR, { recursive: true });

const latestBlock = TO_BLOCK ?? await client.getBlockNumber();
const latestBlockData = await client.getBlock({ blockNumber: latestBlock });
const snapshotAt = new Date(Number(latestBlockData.timestamp) * 1000).toISOString();

console.log(`Exporting Intuition token state through block ${latestBlock} (${snapshotAt})`);

const tokenMeta = await readWrappedTrustMetadata();
const transfers = await exportWrappedTrustTransfers(latestBlock);
const balances = deriveBalances(transfers, latestBlock, snapshotAt);
const nativeBalances = await exportNativeBalances(balances);
const bondingState = await exportBondingState(snapshotAt);
const bondingEpochs = await exportBondingEpochs(bondingState.current_epoch, snapshotAt);

await writeCsv('intuition_wtrust_transfers.csv', transfers);
await writeCsv('intuition_wtrust_balances_latest.csv', balances);
await writeCsv('intuition_native_trust_balances_latest.csv', nativeBalances);
await writeCsv('intuition_trust_bonding_epoch_state.csv', [bondingState]);
await writeCsv('intuition_trust_bonding_epoch_emissions.csv', bondingEpochs);
await writeCsv('intuition_wtrust_metadata.csv', [tokenMeta]);

console.log('Done.');

async function readWrappedTrustMetadata() {
  const [name, symbol, decimals, totalSupply] = await Promise.all([
    safeReadContract({ address: WRAPPED_TRUST, abi: erc20Abi, functionName: 'name' }),
    safeReadContract({ address: WRAPPED_TRUST, abi: erc20Abi, functionName: 'symbol' }),
    safeReadContract({ address: WRAPPED_TRUST, abi: erc20Abi, functionName: 'decimals' }),
    safeReadContract({ address: WRAPPED_TRUST, abi: erc20Abi, functionName: 'totalSupply' }),
  ]);

  return {
    snapshot_at: new Date().toISOString(),
    chain_id: 1155,
    contract_address: WRAPPED_TRUST,
    name,
    symbol,
    decimals: decimals?.toString(),
    total_supply_raw: totalSupply?.toString(),
    total_supply: totalSupply === null ? '' : formatEther(totalSupply),
  };
}

async function exportWrappedTrustTransfers(latestBlockNumber) {
  const rows = [];
  let fromBlock = FROM_BLOCK;

  while (fromBlock <= latestBlockNumber) {
    const toBlock = minBigInt(fromBlock + LOG_CHUNK_SIZE - 1n, latestBlockNumber);
    console.log(`Reading wTRUST Transfer logs ${fromBlock}-${toBlock}`);

    const logs = await client.getLogs({
      address: WRAPPED_TRUST,
      event: erc20Abi.find((item) => item.type === 'event' && item.name === 'Transfer'),
      fromBlock,
      toBlock,
    });

    const blockTimes = new Map();

    for (const log of logs) {
      const blockNumber = log.blockNumber;
      if (!blockTimes.has(blockNumber.toString())) {
        const block = await client.getBlock({ blockNumber });
        blockTimes.set(blockNumber.toString(), new Date(Number(block.timestamp) * 1000).toISOString());
      }

      rows.push({
        block_number: blockNumber.toString(),
        block_time: blockTimes.get(blockNumber.toString()),
        tx_hash: log.transactionHash,
        evt_index: log.logIndex.toString(),
        from_address: normalizeAddress(log.args.from),
        to_address: normalizeAddress(log.args.to),
        amount_raw: log.args.value.toString(),
        amount: formatEther(log.args.value),
      });
    }

    fromBlock = toBlock + 1n;
  }

  rows.sort((a, b) => Number(BigInt(a.block_number) - BigInt(b.block_number)) || Number(BigInt(a.evt_index) - BigInt(b.evt_index)));
  return rows;
}

function deriveBalances(transfers, latestBlockNumber, snapshotAt) {
  const balances = new Map();

  for (const transfer of transfers) {
    const amount = BigInt(transfer.amount_raw);
    if (transfer.from_address !== ZERO) {
      balances.set(transfer.from_address, (balances.get(transfer.from_address) || 0n) - amount);
    }
    if (transfer.to_address !== ZERO) {
      balances.set(transfer.to_address, (balances.get(transfer.to_address) || 0n) + amount);
    }
  }

  return [...balances.entries()]
    .filter(([, balance]) => balance > 0n)
    .sort((a, b) => Number(b[1] - a[1]))
    .map(([address, balance]) => ({
      address,
      balance_raw: balance.toString(),
      balance: formatEther(balance),
      last_block_number: latestBlockNumber.toString(),
      last_updated_at: snapshotAt,
    }));
}

async function exportNativeBalances(wtrustBalances) {
  const addresses = [
    ...new Set([
      TRUST_BONDING.toLowerCase(),
      WRAPPED_TRUST.toLowerCase(),
      ...wtrustBalances.slice(0, MAX_NATIVE_BALANCE_ADDRESSES).map((row) => row.address),
    ]),
  ];

  const rows = [];
  for (const address of addresses) {
    const balance = await client.getBalance({ address });
    rows.push({
      address,
      native_trust_balance_raw: balance.toString(),
      native_trust_balance: formatEther(balance),
      snapshot_at: new Date().toISOString(),
    });
  }

  rows.sort((a, b) => Number(BigInt(b.native_trust_balance_raw) - BigInt(a.native_trust_balance_raw)));
  return rows;
}

async function exportBondingState(snapshotAt) {
  const [
    currentEpoch,
    previousEpoch,
    epochLength,
    epochsPerYear,
    totalBondedBalance,
    totalLocked,
    systemApy,
    systemUtilizationRatio,
  ] = await Promise.all([
    readBonding('currentEpoch'),
    readBonding('previousEpoch'),
    readBonding('epochLength'),
    readBonding('epochsPerYear'),
    readBonding('totalBondedBalance'),
    readBonding('totalLocked'),
    readBonding('getSystemApy'),
    readBonding('getSystemUtilizationRatio'),
  ]);

  const currentEpochEnd = currentEpoch === null
    ? null
    : await readBonding('epochTimestampEnd', [currentEpoch]);

  return {
    snapshot_at: snapshotAt,
    chain_id: 1155,
    contract_address: TRUST_BONDING,
    current_epoch: bigintText(currentEpoch),
    previous_epoch: bigintText(previousEpoch),
    epoch_length_seconds: bigintText(epochLength),
    epochs_per_year: bigintText(epochsPerYear),
    current_epoch_end_timestamp: bigintText(currentEpochEnd),
    current_epoch_end_time: timestampText(currentEpochEnd),
    total_bonded_balance_raw: bigintText(totalBondedBalance),
    total_bonded_balance: etherText(totalBondedBalance),
    total_locked_raw: bigintText(totalLocked),
    total_locked: etherText(totalLocked),
    system_apy_bps: bigintText(systemApy),
    system_apy_pct: systemApy === null ? '' : (Number(systemApy) / 100).toString(),
    system_utilization_ratio_raw: bigintText(systemUtilizationRatio),
  };
}

async function exportBondingEpochs(currentEpoch, snapshotAt) {
  if (currentEpoch === null) return [];

  const start = currentEpoch > EMISSION_EPOCH_LOOKBACK
    ? currentEpoch - EMISSION_EPOCH_LOOKBACK
    : 0n;

  const rows = [];
  for (let epoch = start; epoch <= currentEpoch; epoch += 1n) {
    const [epochEnd, emissions, totalBondedAtEnd, unclaimedRewards] = await Promise.all([
      readBonding('epochTimestampEnd', [epoch]),
      readBonding('emissionsForEpoch', [epoch]),
      readBonding('totalBondedBalanceAtEpochEnd', [epoch]),
      readBonding('getUnclaimedRewardsForEpoch', [epoch]),
    ]);

    rows.push({
      snapshot_at: snapshotAt,
      epoch: epoch.toString(),
      epoch_end_timestamp: bigintText(epochEnd),
      epoch_end_time: timestampText(epochEnd),
      emissions_raw: bigintText(emissions),
      emissions: etherText(emissions),
      total_bonded_balance_at_epoch_end_raw: bigintText(totalBondedAtEnd),
      total_bonded_balance_at_epoch_end: etherText(totalBondedAtEnd),
      unclaimed_rewards_raw: bigintText(unclaimedRewards),
      unclaimed_rewards: etherText(unclaimedRewards),
    });
  }

  return rows;
}

async function readBonding(functionName, args = []) {
  return safeReadContract({
    address: TRUST_BONDING,
    abi: trustBondingAbi,
    functionName,
    args,
  });
}

async function safeReadContract(request) {
  try {
    return await client.readContract(request);
  } catch (error) {
    console.warn(`Read failed: ${request.functionName} (${error.shortMessage || error.message})`);
    return null;
  }
}

async function writeCsv(filename, rows) {
  const path = join(OUT_DIR, filename);
  await writeFile(path, toCsv(rows), 'utf8');
  console.log(`Wrote ${rows.length} rows to ${path}`);
}

function toCsv(rows) {
  if (!rows.length) return '';
  const columns = Object.keys(rows[0]);
  return [
    columns.join(','),
    ...rows.map((row) => columns.map((column) => csvCell(row[column])).join(',')),
  ].join('\n') + '\n';
}

function csvCell(value) {
  if (value === null || value === undefined) return '';
  const text = String(value);
  if (/[",\n\r]/.test(text)) return `"${text.replaceAll('"', '""')}"`;
  return text;
}

function normalizeAddress(address) {
  return (address || ZERO).toLowerCase();
}

function minBigInt(a, b) {
  return a < b ? a : b;
}

function bigintText(value) {
  return value === null ? '' : value.toString();
}

function etherText(value) {
  return value === null ? '' : formatEther(value);
}

function timestampText(value) {
  if (value === null) return '';
  return new Date(Number(value) * 1000).toISOString();
}
