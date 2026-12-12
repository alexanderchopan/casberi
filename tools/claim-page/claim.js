// casberi.app/claim — claim money someone sent you with a link.
//
// The link is https://casberi.app/claim#v1.<eth|base>.<key>. The key is a
// one-time private key that holds the money; it lives in the URL's fragment,
// which a browser never sends to any server. This page reads it, removes it
// from the address bar, keeps it in memory only, and signs ONE transaction:
// the whole balance, less gas, to the address you type.
//
// It talks to an Ethereum node (balances, ENS names) and, for a Base link, a
// Base node. Nothing else: the page's Content-Security-Policy holds the
// browser to that. No analytics, no cookies, no storage.
//
// Source of website/claim/claim.js (built by tools/claim-page/build.sh, which
// bundles viem from the engines' own node_modules). Read this file, not the
// bundle.
import { createPublicClient, http, isAddress, getAddress, formatEther } from 'viem'
import { privateKeyToAccount } from 'viem/accounts'
import { mainnet, base } from 'viem/chains'
import { normalize } from 'viem/ens'

const NODES = {
  eth: { chain: mainnet, url: 'https://ethereum-rpc.publicnode.com', name: 'Ethereum', explorer: 'https://etherscan.io/tx/' },
  base: { chain: base, url: 'https://base-rpc.publicnode.com', name: 'Base', explorer: 'https://basescan.org/tx/' },
}
// The most a transfer may use: 21,000 to an address; a smart account's
// `receive` runs too. Matches the app (ClaimLink.transferGasCap).
const GAS_CAP = 100000n
// Base's GasPriceOracle, getL1FeeUpperBound(200): the most the Ethereum part
// of a transfer's fee can be. Matches the app (ClaimLink.l1FeeCall).
const GAS_ORACLE = '0x420000000000000000000000000000000000000F'
const L1_FEE_CALL = '0xf1c7a58b' + (200).toString(16).padStart(64, '0')

// ENSIP-11: an address for Base is asked by Base's coin type.
const BASE_COIN_TYPE = 0x80000000n | 8453n

/** The link's network and key, or null for anything that is not exactly one. */
export function parseLink(fragment) {
  const m = /^#?v1\.(eth|base)\.([0-9a-f]{64})$/.exec(fragment || '')
  return m ? { net: m[1], key: '0x' + m[2] } : null
}

/** The whole balance less the gas and Base's L1 fee; 0n when nothing is left. */
export function sendable(balance, gas, maxFeePerGas, l1Fee) {
  if (gas <= 0n || gas > GAS_CAP) return 0n
  const left = balance - gas * maxFeePerGas - l1Fee
  return left > 0n ? left : 0n
}

const $ = (id) => document.getElementById(id)
const show = (id) => { document.body.dataset.s = id; for (const s of document.querySelectorAll('section')) s.hidden = s.id !== id }
const eth = (wei) => {
  const s = formatEther(wei)
  const [w, f = ''] = s.split('.')
  return (f ? `${w}.${f.slice(0, 6).replace(/0+$/, '')}`.replace(/\.$/, '') : w) + ' ETH'
}
const tail = (a) => '…' + a.slice(-4)

async function main(fragment = location.hash) {
  if (!fragment) return show('landing')
  const link = parseLink(fragment)
  // The key leaves the address bar at once: not in history, not on screen.
  if (location.hash) history.replaceState(null, '', location.pathname)
  if (!link) return show('broken')

  const net = NODES[link.net]
  const account = privateKeyToAccount(link.key)
  const client = createPublicClient({ chain: net.chain, transport: http(net.url), ccipRead: false })
  const ens = link.net === 'eth' ? client
    : createPublicClient({ chain: mainnet, transport: http(NODES.eth.url), ccipRead: false })
  $('network').textContent = net.name
  $('nodes').textContent = link.net === 'eth' ? 'an Ethereum node' : 'an Ethereum node and a Base node'

  let balance
  try {
    const [nonce, held] = await Promise.all([
      client.getTransactionCount({ address: account.address, blockTag: 'latest' }),
      client.getBalance({ address: account.address }),
    ])
    if (nonce > 0) return show('claimed-already')
    if (held === 0n) return show('empty')
    balance = held
  } catch {
    return show('unreachable')
  }
  $('amount').textContent = eth(balance)
  show('claim')

  let target = null, plan = null, asked = 0
  const field = $('to'), button = $('go'), line = $('line'), resolved = $('resolved')

  async function think() {
    const typed = field.value.trim()
    const mine = ++asked
    target = null; plan = null
    button.disabled = true
    resolved.textContent = ''
    line.textContent = ''
    if (!typed) return
    let address = null
    if (isAddress(typed, { strict: false })) {
      address = getAddress(typed)
    } else if (typed.includes('.')) {
      resolved.textContent = 'Looking it up…'
      try {
        const name = normalize(typed)
        address = link.net === 'base'
          ? (await ens.getEnsAddress({ name, coinType: BASE_COIN_TYPE })) ?? (await ens.getEnsAddress({ name }))
          : await ens.getEnsAddress({ name })
      } catch { address = null }
      if (mine !== asked) return
      if (!address) { resolved.textContent = 'No address on that name here. Paste the address instead.'; return }
      resolved.textContent = getAddress(address)
    } else {
      resolved.textContent = 'An address (0x…) or an ENS name'
      return
    }
    if (address.toLowerCase() === account.address.toLowerCase()) { resolved.textContent = 'That is the link itself'; return }
    try {
      const [estimated, fees, l1] = await Promise.all([
        client.estimateGas({ account: account.address, to: address, value: 1n }),
        client.estimateFeesPerGas(),
        link.net === 'base'
          ? client.call({ to: GAS_ORACLE, data: L1_FEE_CALL }).then((r) => BigInt(r.data ?? '0x0'))
          : Promise.resolve(0n),
      ])
      if (mine !== asked) return
      const gas = estimated * 12n / 10n + 1n
      const value = sendable(balance, gas, fees.maxFeePerGas, l1)
      if (value === 0n) { line.textContent = 'There is too little in this link to pay its gas.'; return }
      target = address
      plan = { gas, value, ...fees }
      line.textContent = `Gas on ${net.name}: up to ${eth(balance - value)}. ${tail(address)} gets about ${eth(value)}.`
      button.disabled = false
    } catch {
      if (mine === asked) line.textContent = `${net.name} didn't answer. Try again in a minute.`
    }
  }

  let timer
  field.addEventListener('input', () => { clearTimeout(timer); timer = setTimeout(think, 400) })

  button.addEventListener('click', async () => {
    if (!target || !plan) return
    button.disabled = true
    field.disabled = true
    button.textContent = 'Claiming…'
    try {
      const raw = await account.signTransaction({
        type: 'eip1559', chainId: net.chain.id, nonce: 0, to: target, value: plan.value, gas: plan.gas,
        maxFeePerGas: plan.maxFeePerGas, maxPriorityFeePerGas: plan.maxPriorityFeePerGas,
      })
      const hash = await client.sendRawTransaction({ serializedTransaction: raw })
      $('sent').textContent = `${eth(plan.value)} is on its way to ${tail(target)}.`
      $('explorer').href = net.explorer + hash
      show('done')
      const receipt = await client.waitForTransactionReceipt({ hash, timeout: 180000 }).catch(() => null)
      if (receipt?.status === 'success') $('sent').textContent = `${eth(plan.value)} is in ${tail(target)}.`
    } catch (e) {
      button.textContent = 'Claim'
      field.disabled = false
      const said = String(e?.shortMessage || e?.message || '')
      line.textContent = /nonce|already known/i.test(said) ? 'This link was just claimed.' : "It didn't go. Try again in a minute."
      button.disabled = false
    }
  })
}

// The landing: a link pasted whole (the page's address, then #v1.…) opens the
// claim without leaving the page.
function landing() {
  const field = $('paste'), line = $('pasteline')
  $('open').addEventListener('click', () => {
    const typed = field.value.trim(), at = typed.lastIndexOf('#')
    const fragment = at >= 0 ? typed.slice(at) : typed
    if (!parseLink(fragment)) { line.textContent = "That isn't a Casberi link."; return }
    field.value = ''
    line.textContent = ''
    main(fragment)
  })
}

if (typeof document !== 'undefined') { landing(); main() }
