// Railgun engine merge request !21, "harden V2 sync and POI generation
// against flaky RPCs" (gitlab.com/railgun-protocol/community/engine, opened
// 2026-11-05, unreleased as of 2026-12-11), carried here against 9.9.1's
// compiled dist until a release has it. build.mjs applies it as the bundle
// loads each file; node_modules stays as npm installed it, so `npm ci` and
// `--check` still reproduce. Every edit must match exactly once, and the
// engine must be the version named, or the build stops: a bump means this
// file is re-read against the new code (and deleted once it ships upstream).
//
// What it changes, all of it the MR's:
// - a getLogs range that fails is retried once after 1 s, then halved, lower
//   half first, down to a single block (a free or Tor-reached node refuses
//   wide ranges; 9.9.1 retried the SAME range 30 times on a timeout only);
// - the chain-tip read and the V2 root check are retried after 1, 2 and 4 s
//   (a node behind the tip answers "unknown root" for a root just written);
// - a POI proof that failed waits 30 s, doubling to 30 min, before the next
//   AUTOMATIC run proves it again (9.9.1 re-proved it on every balance read).
//   `refreshPOIsForAllTXIDVersions` clears the wait; engine.js's `reportPOIs`
//   runs after every sync and does not, so a failing proof waits its turn.

export const pkg = '@railgun-community/engine';
export const version = '9.9.1';

const RETRY = `
// Casberi: engine MR !21's retryAfterDelays.
async function retryAfterDelays(fn, delays, shouldRetry, label) {
    for (const waitMs of delays) {
        let cause;
        try {
            const result = await fn();
            if (!shouldRetry(result)) {
                return result;
            }
            cause = 'result not accepted';
        }
        catch (err) {
            cause = \`threw \${err instanceof Error ? err.message : String(err)}\`;
        }
        require("../debugger/debugger").default.log(\`\${label} \${cause}, retrying in \${waitMs} ms\`);
        await (0, exports.delay)(waitMs);
    }
    return fn();
}
exports.retryAfterDelays = retryAfterDelays;
// Casberi: engine MR !21's queryBlockRange.
async function queryBlockRange(startBlock, endBlock, query, retryDelaysMs = [1000]) {
    try {
        return await retryAfterDelays(() => query(startBlock, endBlock), retryDelaysMs, () => false, \`Block range \${startBlock}-\${endBlock}\`);
    }
    catch (err) {
        if (startBlock >= endBlock) {
            throw err;
        }
    }
    const mid = Math.floor((startBlock + endBlock) / 2);
    require("../debugger/debugger").default.log(\`Block range \${startBlock}-\${endBlock} keeps failing, splitting at \${mid}\`);
    const lower = await queryBlockRange(startBlock, mid, query, retryDelaysMs);
    const upper = await queryBlockRange(mid + 1, endBlock, query, retryDelaysMs);
    return [...lower, ...upper];
}
exports.queryBlockRange = queryBlockRange;
//# sourceMappingURL=promises.js.map`;

const BACKOFF = `
// Casberi: engine MR !21's POIGenerationBackoff, in memory (a restart retries every proof).
class POIGenerationBackoff {
    failures = new Map();
    static key(chain, txidVersion, railgunTxid, listKey) {
        return \`\${chain.type}:\${chain.id}|\${txidVersion}|\${railgunTxid}|\${listKey}\`;
    }
    recordFailure(chain, txidVersion, railgunTxid, listKey, errMessage) {
        const key = POIGenerationBackoff.key(chain, txidVersion, railgunTxid, listKey);
        const failures = (this.failures.get(key)?.failures ?? 0) + 1;
        const delayMs = Math.min(30000 * 2 ** (failures - 1), 30 * 60 * 1000);
        this.failures.set(key, { failures, errMessage, retryAt: Date.now() + delayMs });
    }
    recordSuccess(chain, txidVersion, railgunTxid, listKey) {
        this.failures.delete(POIGenerationBackoff.key(chain, txidVersion, railgunTxid, listKey));
    }
    getDeferredFailure(chain, txidVersion, railgunTxid, listKey) {
        const failure = this.failures.get(POIGenerationBackoff.key(chain, txidVersion, railgunTxid, listKey));
        return failure && failure.retryAt > Date.now() ? failure : undefined;
    }
    clearChain(chain) {
        const prefix = \`\${chain.type}:\${chain.id}|\`;
        for (const key of this.failures.keys()) {
            if (key.startsWith(prefix)) {
                this.failures.delete(key);
            }
        }
    }
}
`;

export const files = {
  'dist/utils/promises.js': [
    ['//# sourceMappingURL=promises.js.map', RETRY],
  ],
  'dist/contracts/railgun-smart-wallet/V2/railgun-smart-wallet.js': [
    [`    async scanAllEvents(startBlock, endBlock, retryCount = 0) {
        try {
            const events = await (0, promises_1.promiseTimeout)(
            // @ts-expect-error - Use * to request all events
            this.contract.queryFilter('*', startBlock, endBlock), EVENTS_SCAN_TIMEOUT, SCAN_TIMEOUT_ERROR_MESSAGE);`,
     `    async scanAllEvents(startBlock, endBlock) {
        try {
            const events = await (0, promises_1.queryBlockRange)(startBlock, endBlock, (start, end) => (0, promises_1.promiseTimeout)(this.contract.queryFilter('*', start, end), EVENTS_SCAN_TIMEOUT, SCAN_TIMEOUT_ERROR_MESSAGE));`],
    [`            if (retryCount < MAX_SCAN_RETRIES && cause.message === SCAN_TIMEOUT_ERROR_MESSAGE) {
                const retry = retryCount + 1;
                debugger_1.default.log(\`[Chain \${this.chain.type}:\${this.chain.id}]: Scan query error at block \${startBlock}. Retrying \${MAX_SCAN_RETRIES - retry} times.\`);
                debugger_1.default.error(err);
                return this.scanAllEvents(startBlock, endBlock, retry);
            }
            debugger_1.default.log(\`[Chain \${this.chain.type}:\${this.chain.id}]: Scan failed at block \${startBlock}. No longer retrying.\`);`,
     `            debugger_1.default.log(\`[Chain \${this.chain.type}:\${this.chain.id}]: Scan failed in blocks \${startBlock}-\${endBlock}. No longer retrying.\`);`],
  ],
  'dist/railgun-engine.js': [
    ['            const latestBlock = await railgunSmartWalletContract.contract.runner.provider.getBlockNumber();',
     `            const { provider } = railgunSmartWalletContract.contract.runner;
            const latestBlock = await (0, promises_1.retryAfterDelays)(() => provider.getBlockNumber(), [1000, 2000, 4000], () => false, \`Chain tip read for chain \${chain.type}:\${chain.id}\`);`],
    [`            case poi_types_1.TXIDVersion.V2_PoseidonMerkle:
                return contract_store_1.ContractStore.railgunSmartWalletContracts
                    .getOrThrow(null, chain)
                    .validateMerkleroot(tree, merkleroot);`,
     `            case poi_types_1.TXIDVersion.V2_PoseidonMerkle:
                // A node can answer from a block before the root was recorded, so an unknown
                // root is asked again; a known root is final (rootHistory is append-only).
                return (0, promises_1.retryAfterDelays)(() => contract_store_1.ContractStore.railgunSmartWalletContracts
                    .getOrThrow(null, chain)
                    .validateMerkleroot(tree, merkleroot), [1000, 2000, 4000], (isValid) => !isValid, \`Merkleroot validation for chain \${chain.type}:\${chain.id} tree \${tree}\`);`],
  ],
  'dist/wallet/abstract-wallet.js': [
    ['const poi_1 = require("../poi/poi");', `const poi_1 = require("../poi/poi");${BACKOFF}`],
    ['    generatingPOIsForChain = new registry_1.Registry();',
     '    generatingPOIsForChain = new registry_1.Registry();\n    poiGenerationBackoff = new POIGenerationBackoff();'],
    ['            const generatePOIsDatas = [];\n',
     '            const generatePOIsDatas = [];\n            const deferredPOIsDatas = [];\n'],
    [`                        generatePOIsDatas.push({
                            railgunTxid,
                            txid: railgunTransaction.txid,
                            listKey,
                            isLegacyPOIProof,
                            orderedSpentTXOs,
                            txidMerkletreeData,
                            sentCommitmentsForRailgunTxid,
                            unshieldEventsForRailgunTxid,
                        });`,
     `                        const generatePOIsData = {
                            railgunTxid,
                            txid: railgunTransaction.txid,
                            listKey,
                            isLegacyPOIProof,
                            orderedSpentTXOs,
                            txidMerkletreeData,
                            sentCommitmentsForRailgunTxid,
                            unshieldEventsForRailgunTxid,
                        };
                        // A request for one txid is explicit, so it regenerates even a deferred proof.
                        const deferredFailure = (0, is_defined_1.isDefined)(railgunTxidFilter)
                            ? undefined
                            : this.poiGenerationBackoff.getDeferredFailure(chain, txidVersion, railgunTxid, listKey);
                        if ((0, is_defined_1.isDefined)(deferredFailure)) {
                            deferredPOIsDatas.push({ data: generatePOIsData, failure: deferredFailure });
                        }
                        else {
                            generatePOIsDatas.push(generatePOIsData);
                        }`],
    [`            for (let i = 0; i < generatePOIsDatas.length; i += 1) {
                try {
                    await this.generatePOIsForRailgunTxidAndListKey(txidVersion, chain, generatePOIsDatas[i], i, generatePOIsDatas.length);
                }`,
     `            const totalCount = generatePOIsDatas.length + deferredPOIsDatas.length;
            for (let i = 0; i < generatePOIsDatas.length; i += 1) {
                const { railgunTxid, listKey } = generatePOIsDatas[i];
                try {
                    await this.generatePOIsForRailgunTxidAndListKey(txidVersion, chain, generatePOIsDatas[i], i, totalCount);
                    this.poiGenerationBackoff.recordSuccess(chain, txidVersion, railgunTxid, listKey);
                }`],
    [`                    // Capture error, but continue with all POIs. Throw the error after.
                    generatePOIErrors.push({`,
     `                    this.poiGenerationBackoff.recordFailure(chain, txidVersion, railgunTxid, listKey, err.message);
                    // Capture error, but continue with all POIs. Throw the error after.
                    generatePOIErrors.push({`],
    [`            this.generatingPOIsForChain.set(null, chain, false);
            if (generatePOIErrors.length > 0) {`,
     `            this.generatingPOIsForChain.set(null, chain, false);
            // A deferred proof fails the run, as it would have done had it been regenerated.
            if (!generatePOIErrors.length && deferredPOIsDatas.length > 0) {
                const { data, failure } = deferredPOIsDatas[0];
                generatePOIErrors.push({ index: generatePOIsDatas.length, errMessage: failure.errMessage, generatePOIData: data });
            }
            if (generatePOIErrors.length > 0) {`],
    [`                listKey, txid, railgunTxid, index, // index
                generatePOIsDatas.length, errMessage);`,
     `                listKey, txid, railgunTxid, index, // index
                totalCount, errMessage);`],
    [`    async refreshPOIsForAllTXIDVersions(chain, forceRefresh) {
`,
     `    async refreshPOIsForAllTXIDVersions(chain, forceRefresh) {
        // An explicit refresh retries deferred proofs.
        this.poiGenerationBackoff.clearChain(chain);
`],
  ],
};
