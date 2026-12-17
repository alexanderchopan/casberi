// Tacit's move (vendor/dapp/starfish/wallet/move.js) imports its site's
// private route. In the engine every request leaves through net.js, and
// src/starfish.js always hands the move `moveFetch` and its own reads, so
// these are never asked; if one were, it refuses rather than go another way.
const no = () => { throw new Error('the engine has no other route'); };
export const apiFetch = () => () => Promise.reject(new Error('the engine has no other route'));
export const walletRpcFetch = () => no;
