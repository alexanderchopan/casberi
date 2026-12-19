// casberi.app/claim — claim money someone sent you with a link.
//
// The link is https://casberi.app/claim#v1.<eth|base>.<key>. The key is a
// one-time private key that holds the money; it lives in the URL's fragment,
// which a browser never sends to any server. This page reads it, removes it
// from the address bar, keeps it in memory only, and signs ONE transaction:
// the whole balance, less gas, to the address you type. A USDC link holds
// USDC and ETH beside it for the gas: the page signs two, the USDC and then
// the ETH its gas left, both to that address.
//
// It talks to an Ethereum node (balances, ENS names) and, for a Base link, a
// Base node. Nothing else: the page's Content-Security-Policy holds the
// browser to that. No analytics, no cookies, no storage.
//
// Source of website/claim/claim.js (built by tools/claim-page/build.sh, which
// bundles viem from the engines' own node_modules). Read this file, not the
// bundle.
import { createPublicClient, http, isAddress, getAddress, formatEther, formatUnits, encodeFunctionData, erc20Abi } from 'viem'
import { privateKeyToAccount } from 'viem/accounts'
import { mainnet, base } from 'viem/chains'
import { normalize } from 'viem/ens'

const NODES = {
  eth: { chain: mainnet, url: 'https://ethereum-rpc.publicnode.com', name: 'Ethereum', explorer: 'https://etherscan.io/tx/',
    usdc: '0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48' },
  base: { chain: base, url: 'https://base-rpc.publicnode.com', name: 'Base', explorer: 'https://basescan.org/tx/',
    usdc: '0x833589fcd6edb6e08f4c7c32d4f71b54bda02913' },
}
// The most a USDC transfer may use. Matches the app (ClaimLink.tokenGasCap).
const TOKEN_GAS_CAP = 100000n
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

/** The ETH a USDC link holds once its USDC's transfer is paid; -1n when it
 *  cannot pay it. Matches the app (ClaimLink.afterToken). */
export function afterToken(eth, gas, maxFeePerGas, l1Fee) {
  if (gas <= 0n || gas > TOKEN_GAS_CAP) return -1n
  const left = eth - gas * maxFeePerGas - l1Fee
  return left >= 0n ? left : -1n
}

const $ = (id) => document.getElementById(id)
const show = (id) => { document.body.dataset.s = id; for (const s of document.querySelectorAll('section')) s.hidden = s.id !== id }
const eth = (wei) => {
  const s = formatEther(wei)
  const [w, f = ''] = s.split('.')
  return (f ? `${w}.${f.slice(0, 6).replace(/0+$/, '')}`.replace(/\.$/, '') : w) + ' ETH'
}
const usd = (units) => {
  const [w, f = ''] = formatUnits(units, 6).split('.')
  return (f ? `${w}.${f.slice(0, 2).padEnd(2, '0')}` : w) + ' USDC'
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

  let balance, dollars
  try {
    const [nonce, held, usdcHeld] = await Promise.all([
      client.getTransactionCount({ address: account.address, blockTag: 'latest' }),
      client.getBalance({ address: account.address }),
      client.readContract({ address: net.usdc, abi: erc20Abi, functionName: 'balanceOf', args: [account.address] }),
    ])
    if (nonce > 0) return show('claimed-already')
    if (held === 0n && usdcHeld === 0n) return show('empty')
    balance = held
    dollars = usdcHeld
  } catch {
    return show('unreachable')
  }
  // A USDC link says its USDC; the ETH beside it is its gas.
  $('amount').textContent = dollars > 0n ? usd(dollars) : eth(balance)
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
      const token = dollars > 0n
        ? encodeFunctionData({ abi: erc20Abi, functionName: 'transfer', args: [address, dollars] }) : null
      const [estimated, tokenEstimated, fees, l1] = await Promise.all([
        client.estimateGas({ account: account.address, to: address, value: 1n }),
        token ? client.estimateGas({ account: account.address, to: net.usdc, data: token }) : Promise.resolve(0n),
        client.estimateFeesPerGas(),
        link.net === 'base'
          ? client.call({ to: GAS_ORACLE, data: L1_FEE_CALL }).then((r) => BigInt(r.data ?? '0x0'))
          : Promise.resolve(0n),
      ])
      if (mine !== asked) return
      const gas = estimated * 12n / 10n + 1n
      let tokenGas = 0n, ethLeft = balance
      if (token) {
        tokenGas = tokenEstimated * 12n / 10n + 1n
        if (tokenGas > TOKEN_GAS_CAP) tokenGas = TOKEN_GAS_CAP
        ethLeft = afterToken(balance, tokenGas, fees.maxFeePerGas, l1)
        if (ethLeft < 0n) { line.textContent = 'There is too little ETH in this link to pay its gas.'; return }
      }
      // A USDC link's ETH goes too when its own gas leaves some.
      const value = sendable(ethLeft, gas, fees.maxFeePerGas, l1)
      if (!token && value === 0n) { line.textContent = 'There is too little in this link to pay its gas.'; return }
      target = address
      plan = { gas, value, token, tokenGas, ...fees }
      const gets = token ? (value > 0n ? `${usd(dollars)} and about ${eth(value)}` : usd(dollars)) : `about ${eth(value)}`
      line.textContent = `Gas on ${net.name}: up to ${eth(balance - value)}. ${tail(address)} gets ${gets}.`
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
      const fee = { maxFeePerGas: plan.maxFeePerGas, maxPriorityFeePerGas: plan.maxPriorityFeePerGas }
      // The USDC first (nonce 0), then the ETH its gas left (nonce 1).
      const txs = []
      if (plan.token) txs.push({ to: net.usdc, value: 0n, data: plan.token, gas: plan.tokenGas })
      if (plan.value > 0n) txs.push({ to: target, value: plan.value, gas: plan.gas })
      const signed = await Promise.all(txs.map((t, nonce) => account.signTransaction({ type: 'eip1559', chainId: net.chain.id, nonce, ...t, ...fee })))
      const hash = await client.sendRawTransaction({ serializedTransaction: signed[0] })
      // The ETH after it: should it not go, the USDC still has.
      const rest = signed[1] ? client.sendRawTransaction({ serializedTransaction: signed[1] }).catch(() => null) : Promise.resolve(null)
      const what = plan.token ? (plan.value > 0n ? `${usd(dollars)} and ${eth(plan.value)}` : usd(dollars)) : eth(plan.value)
      const ethWent = await rest
      const said = plan.token && plan.value > 0n && !ethWent ? usd(dollars) : what
      $('sent').textContent = `${said} is on its way to ${tail(target)}.`
      $('explorer').href = net.explorer + hash
      show('done')
      const receipt = await client.waitForTransactionReceipt({ hash, timeout: 180000 }).catch(() => null)
      if (receipt?.status === 'success') $('sent').textContent = `${said} is in ${tail(target)}.`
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
