#ifndef HELIOSSHIM_H
#define HELIOSSHIM_H

#include <stdbool.h>
#include <stdint.h>

// Casberi's C interface to Helios, `Vendor/HeliosKit/rust/src/lib.rs`, restated
// for a Clang module (see Package.swift).

typedef struct helios_session helios_session;

/// Called once per request, on a Helios thread: `json` is the verified result
/// as a node would have answered it (`ok`), or a JSON string naming why not.
typedef void (*helios_callback)(void *ctx, bool ok, const char *json);

/// Starts a session from a JSON config (`consensus`, `execution`,
/// `checkpoint`, optional `consensusProxy`, `executionProxy`, `executionSecond`, `syncWait`).
/// NULL on failure, with the reason in `*error` (free it with `helios_free`).
helios_session *helios_start(const char *config, char **error);
void helios_request(helios_session *session, const char *method, const char *params,
                    void *ctx, helios_callback cb);
void helios_stop(helios_session *session);
void helios_free(char *string);
/// Reads sent to `executionSecond` since the app started, for its receipts.
uint64_t helios_second_asked(void);
const char *helios_version(void);

/// The linked Helios's version — proves the archive linked.
const char *heliosshim_version(void);

#endif
