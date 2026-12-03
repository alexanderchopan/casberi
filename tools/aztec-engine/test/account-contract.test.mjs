// An account's address must not move when the Aztec packages do (prd §2045).
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { loadContractArtifact } from '@aztec-labs/stdlib/abi';
import { getContractClassFromArtifact } from '@aztec-labs/stdlib/contract';
import { SchnorrInitializerlessAccountContract } from '@aztec-labs/accounts/schnorr';
import { getAccountContractAddress } from '@aztec-labs/aztec.js/account';
import { Fr, GrumpkinScalar } from '@aztec-labs/aztec.js/fields';
import { pinAccounts } from '../src/account-contract.js';

const json = JSON.parse(fs.readFileSync(new URL('../src/account-contract.json', import.meta.url)));
if (process.env.MUTATION === 'installed') { // what 6.1.0 did: the installed package's own contract
  const installed = new URL('../node_modules/@aztec-labs/accounts/artifacts/SchnorrInitializerlessAccount.json', import.meta.url);
  Object.assign(json, JSON.parse(fs.readFileSync(installed)));
}

test('the class id is the one accounts were made with', async () => {
  const { id } = await getContractClassFromArtifact(loadContractArtifact(json));
  assert.equal(id.toString(), '0x222287bfcd04411264393983dd8d01ca5ea9ae305d1a10a1e6d8deef7f17659b');
});

test('one key gives one address, whatever is installed', async () => {
  const wallet = { accountContracts: { getSchnorrInitializerlessAccountContract: async k => new SchnorrInitializerlessAccountContract(k) } };
  pinAccounts(wallet, json);
  const contract = await wallet.accountContracts.getSchnorrInitializerlessAccountContract(new GrumpkinScalar(7n));
  const address = await getAccountContractAddress(contract, new Fr(5n), Fr.ZERO);
  assert.equal(address.toString(), '0x07a12c3d05aed59347ba2133c97858b3015c5cb8c0daf60be9b5fd451c338089');
});

test('a wallet that takes no account contract is refused', () => {
  assert.throws(() => pinAccounts({}, json));
});
