//! Casberi's C interface to Helios: an Ethereum light client that checks what a
//! node answers against the beacon chain's sync committee before the app uses it.
//!
//! One session at a time (`helios_start` … `helios_stop`). A request waits for
//! the session to sync, then answers with the JSON a node would have returned
//! (`"0x…"`), verified; anything it cannot verify is an error, never the node's
//! unverified answer. Proxies are per session (`helios_common::net`, a Casberi
//! patch): the beacon host over Tor, your own node directly.
use std::ffi::{c_char, c_void, CStr, CString};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::str::FromStr;
use std::sync::Arc;
use std::time::Duration;

use alloy::eips::BlockId;
use alloy::primitives::{Address, B256, U256};
use alloy::rpc::types::TransactionRequest;
use helios_core::client::api::HeliosApi;
use helios_ethereum::config::networks::Network;
use helios_ethereum::database::ConfigDB;
use helios_ethereum::spec::Ethereum;
use helios_ethereum::EthereumClientBuilder;
use serde_json::{json, Value};

pub type Callback = extern "C" fn(ctx: *mut c_void, ok: bool, json: *const c_char);

pub struct Session {
    rt: tokio::runtime::Runtime,
    api: Arc<dyn HeliosApi<Ethereum>>,
    sync_wait: Duration,
}

/// A request's way back. It answers exactly once: with the result, or, if the
/// session stops first and drops the request, with "stopped" — so a caller
/// waiting on it is never left waiting.
struct Pending {
    ctx: *mut c_void,
    cb: Callback,
    done: bool,
}
unsafe impl Send for Pending {}

impl Pending {
    fn answer(mut self, result: eyre::Result<Value>) {
        self.done = true;
        reply(self.cb, self.ctx, result);
    }
}

impl Drop for Pending {
    fn drop(&mut self) {
        if !self.done {
            reply(self.cb, self.ctx, Err(eyre::eyre!("stopped")));
        }
    }
}

fn text(p: *const c_char) -> String {
    if p.is_null() { return String::new() }
    unsafe { CStr::from_ptr(p) }.to_string_lossy().into_owned()
}

fn reply(cb: Callback, ctx: *mut c_void, result: eyre::Result<Value>) {
    let (ok, body) = match result {
        Ok(v) => (true, v.to_string()),
        Err(e) => (false, Value::String(format!("{e:#}")).to_string()),
    };
    let c = CString::new(body).unwrap_or_default();
    cb(ctx, ok, c.as_ptr());
}

/// Starts a session from a JSON object: `consensus` and `execution` (URLs),
/// `checkpoint` (a finalized beacon block root, at most 14 days old: an older
/// one is refused, never replaced), and optional `consensusProxy` /
/// `executionProxy` (`socks5h://…`), `executionSecond` (a second node, asked
/// when the first is slow or fails) and `syncWait` (seconds). Returns NULL and
/// writes the reason to `error` (freed with `helios_free`) on failure.
#[no_mangle]
pub extern "C" fn helios_start(config: *const c_char, error: *mut *mut c_char) -> *mut Session {
    let started = catch_unwind(AssertUnwindSafe(|| start(&text(config))));
    let failure = match started {
        Ok(Ok(session)) => return Box::into_raw(Box::new(session)),
        Ok(Err(e)) => format!("{e:#}"),
        Err(_) => "helios panicked while starting".to_string(),
    };
    if !error.is_null() {
        unsafe { *error = CString::new(failure).unwrap_or_default().into_raw() };
    }
    std::ptr::null_mut()
}

fn start(config: &str) -> eyre::Result<Session> {
    let c: Value = serde_json::from_str(config)?;
    let field = |k: &str| c.get(k).and_then(Value::as_str).map(str::to_string);
    let consensus = field("consensus").ok_or_else(|| eyre::eyre!("no consensus host"))?;
    let execution = field("execution").ok_or_else(|| eyre::eyre!("no execution node"))?;
    let checkpoint = B256::from_str(&field("checkpoint").ok_or_else(|| eyre::eyre!("no checkpoint"))?)?;
    let sync_wait = Duration::from_secs(c.get("syncWait").and_then(Value::as_u64).unwrap_or(30));
    helios_common::net::set_proxies(field("consensusProxy"), field("executionProxy"));
    helios_common::net::set_execution_second(field("executionSecond"));

    let rt = tokio::runtime::Builder::new_multi_thread()
        .worker_threads(2)
        .thread_name("helios")
        .enable_all()
        .build()?;
    let client = rt.block_on(async {
        EthereumClientBuilder::<ConfigDB>::new()
            .network(Network::Mainnet)
            .consensus_rpc(consensus.as_str())?
            .execution_rpc(execution.as_str())?
            .checkpoint(checkpoint)
            .strict_checkpoint_age()
            .with_config_db()
            .build()
    })?;
    let api: Arc<dyn HeliosApi<Ethereum>> = (*client).clone();
    Ok(Session { rt, api, sync_wait })
}

/// Answers one JSON-RPC read, verified: `eth_blockNumber`, `eth_chainId`,
/// `eth_getBalance`, `eth_getTransactionCount`, `eth_getCode`,
/// `eth_getStorageAt`, `eth_call`, and `helios_checkpoint` (the newest
/// finalized checkpoint, to keep for the next session). `cb` runs once, on a
/// Helios thread.
#[no_mangle]
pub extern "C" fn helios_request(session: *mut Session, method: *const c_char, params: *const c_char,
                                 ctx: *mut c_void, cb: Callback) {
    let pending = Pending { ctx, cb, done: false };
    if session.is_null() {
        return pending.answer(Err(eyre::eyre!("no session")));
    }
    let s = unsafe { &*session };
    let (method, params) = (text(method), text(params));
    let api = s.api.clone();
    let wait = s.sync_wait;
    s.rt.spawn(async move {
        let pending = pending;
        let answer = AssertUnwindSafe(answer(api, wait, method, params));
        let result = match futures_catch(answer).await {
            Some(r) => r,
            None => Err(eyre::eyre!("helios panicked")),
        };
        pending.answer(result);
    });
}

async fn futures_catch<F: std::future::Future<Output = eyre::Result<Value>> + Send + 'static>(f: AssertUnwindSafe<F>) -> Option<eyre::Result<Value>> {
    tokio::spawn(f).await.ok()
}

fn quantity(v: impl Into<U256>) -> Value {
    Value::String(format!("0x{:x}", v.into()))
}

fn arg<T: serde::de::DeserializeOwned>(p: &[Value], i: usize) -> eyre::Result<T> {
    Ok(serde_json::from_value(p.get(i).cloned().ok_or_else(|| eyre::eyre!("missing parameter {i}"))?)?)
}

fn block(p: &[Value], i: usize) -> eyre::Result<BlockId> {
    match p.get(i) {
        None | Some(Value::Null) => Ok(BlockId::latest()),
        Some(v) => Ok(serde_json::from_value(v.clone())?),
    }
}

/// Waits for the first verified head. Helios reports a failed first block
/// (one request over Tor that did not answer) and keeps trying with the next
/// head, so a failure is retried until the deadline and only then returned.
async fn synced(api: &Arc<dyn HeliosApi<Ethereum>>, wait: Duration) -> eyre::Result<()> {
    let deadline = tokio::time::Instant::now() + wait;
    loop {
        match tokio::time::timeout_at(deadline, api.wait_synced()).await {
            Ok(Ok(())) => return Ok(()),
            Err(_) => return Err(eyre::eyre!("did not sync within {}s", wait.as_secs())),
            Ok(Err(e)) => {
                if tokio::time::Instant::now() + Duration::from_secs(2) >= deadline {
                    return Err(e);
                }
                tokio::time::sleep(Duration::from_secs(2)).await;
            }
        }
    }
}

async fn answer(api: Arc<dyn HeliosApi<Ethereum>>, wait: Duration, method: String, params: String) -> eyre::Result<Value> {
    let p: Vec<Value> = if params.is_empty() { vec![] } else { serde_json::from_str(&params)? };
    synced(&api, wait).await?;
    // Every read here is idempotent, and over Tor one request in a few dozen
    // stalls to its timeout or drops (measured): ask again, twice at most.
    let mut tries = 0;
    loop {
        match read(&api, &method, &p).await {
            Err(e) if tries < 2 && transient(&e) => tries += 1,
            done => return done,
        }
    }
}

/// A request that never reached the node or never came back, as opposed to
/// an answer that did not prove (never retried: a lie is not transient).
fn transient(e: &eyre::Report) -> bool {
    let t = format!("{e:#}").to_lowercase();
    t.contains("error sending request") || t.contains("timed out") || t.contains("connection")
}

async fn read(api: &Arc<dyn HeliosApi<Ethereum>>, method: &str, p: &[Value]) -> eyre::Result<Value> {
    let p = p.to_vec();
    Ok(match method {
        "eth_blockNumber" => quantity(api.get_block_number().await?),
        "eth_chainId" => quantity(U256::from(api.get_chain_id().await)),
        "eth_getBalance" => quantity(api.get_balance(arg::<Address>(&p, 0)?, block(&p, 1)?).await?),
        "eth_getTransactionCount" => quantity(U256::from(api.get_nonce(arg::<Address>(&p, 0)?, block(&p, 1)?).await?)),
        "eth_getCode" => json!(api.get_code(arg::<Address>(&p, 0)?, block(&p, 1)?).await?),
        "eth_getStorageAt" => {
            json!(api.get_storage_at(arg::<Address>(&p, 0)?, arg::<U256>(&p, 1)?, block(&p, 2)?).await?)
        }
        "eth_call" => json!(api.call(&arg::<TransactionRequest>(&p, 0)?, block(&p, 1)?, None).await?),
        "helios_checkpoint" => json!(api.current_checkpoint().await?),
        other => eyre::bail!("{other} is not verified here"),
    })
}

/// Ends the session: its threads stop and its requests are dropped.
#[no_mangle]
pub extern "C" fn helios_stop(session: *mut Session) {
    if session.is_null() { return }
    let s = unsafe { Box::from_raw(session) };
    let _ = catch_unwind(AssertUnwindSafe(|| {
        let api = s.api.clone();
        s.rt.block_on(async move { api.shutdown().await });
        s.rt.shutdown_timeout(Duration::from_secs(2));
    }));
}

/// Frees a string Helios handed out (`helios_start`'s error).
#[no_mangle]
pub extern "C" fn helios_free(p: *mut c_char) {
    if !p.is_null() { drop(unsafe { CString::from_raw(p) }) }
}

/// Reads sent to `executionSecond` since the process started.
#[no_mangle]
pub extern "C" fn helios_second_asked() -> u64 {
    helios_common::net::second_asked()
}

/// The Helios release this was built from, proving the archive linked.
#[no_mangle]
pub extern "C" fn helios_version() -> *const c_char {
    concat!("helios ", env!("HELIOS_VERSION"), "\0").as_ptr() as *const c_char
}
