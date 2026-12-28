// C interface to the Rust engine (core/src/ffi.rs).

#ifndef FUTZ_CORE_H
#define FUTZ_CORE_H

typedef struct FZCore FZCore;

// Opens the engine with its database under `data_dir`. Returns NULL on
// failure, with a message in *error (if error is not NULL) to release with
// fz_string_free. The engine lives for the rest of the process.
FZCore *fz_open(const char *data_dir, char **error);

// Calls `method` with `args` (a JSON object, or NULL for none). Blocks; call it
// off the main thread. Returns {"ok": <result>} (with a "record" beside it if
// that beat your best) or
// {"error": {"code": <int or null>, "message": "..."}}, to release with
// fz_string_free. Methods are listed in core/src/api/.
char *fz_call(const FZCore *core, const char *method, const char *args);

void fz_string_free(char *s);

#endif
