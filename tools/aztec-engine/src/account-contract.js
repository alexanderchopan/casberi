// YOUR ACCOUNT'S CONTRACT NEVER CHANGES (prd §2045). An Aztec account's address
// is worked out from its contract's class id, and the class id from the
// artifact's own metadata, the Aztec version it was built with included. So
// 6.1.0's package, whose account code is byte for byte 6.0.0's, gave every
// account another address: its money and its gas stayed at the old one.
//
// account-contract.json is @aztec-labs/accounts 6.0.0's
// SchnorrInitializerlessAccount with its debug file map emptied (the class id
// does not read it). `test/account-contract.test.mjs` holds the class id and one
// address. Replace it only for a rollup where accounts must move anyway.
import { loadContractArtifact } from '@aztec-labs/stdlib/abi';

let artifact = null;

// The wallet's own account contract, with the artifact above in place of the
// installed package's.
export function pinned(contract, json) {
  contract.getContractArtifact = async () => (artifact ??= loadContractArtifact(json));
  return contract;
}

// Makes `wallet` build every account from the pinned contract.
export function pinAccounts(wallet, json) {
  const provider = wallet.accountContracts;
  if (typeof provider?.getSchnorrInitializerlessAccountContract !== 'function') {
    throw new Error('the wallet no longer takes an account contract'); // never fall back to another address
  }
  const build = provider.getSchnorrInitializerlessAccountContract.bind(provider);
  provider.getSchnorrInitializerlessAccountContract = async key => pinned(await build(key), json);
}
