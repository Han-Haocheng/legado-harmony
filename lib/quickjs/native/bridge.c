/*
 * libquickjsbridge.so — J1 QuickJS NAPI bridge for HarmonyOS (pure C, no libc++).
 *
 * Design notes
 * ------------
 * - Handle based: one JSRuntime/JSContext per handle, kept alive between calls
 *   (J2 keeps a single long-lived runtime inside the worker thread).
 * - JS_SetMemoryLimit / JS_SetMaxStackSize / JS_SetInterruptHandler are all wired.
 * - The source string handed in by ArkTS is memcpy'd into a private buffer before
 *   JS_Eval. QuickJS may write into the buffer it is given (and J0 observed it does
 *   in some paths), so passing the NAPI string storage straight through corrupts the
 *   caller's heap. This is the single most important known pitfall.
 * - Exceptions are flattened to name / message / stack so ArkTS can rebuild a real
 *   Error (see JsEngineError.ets).
 * - setHostObject() only records the ArkTS callbacks object for now: the JS->NAPI
 *   trampoline is L3 work. The registry + lifetime handling is in place so L3 can
 *   plug in napi_call_function without reworking the bridge.
 */
#include "napi/native_api.h"
#include "quickjs.h"

#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dlfcn.h>
#include <strings.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

/* ------------------------------------------------------------------ utils */

/* OS thread id. NAPI envs are thread scoped: an env used from a foreign thread
 * aborts the process (measured on device, see docs/L3-HOST-BRIDGE.md). */
static int cur_tid(void) {
    return (int)syscall(SYS_gettid);
}

/* Hard cap for one JS<->ArkTS payload. The largest real case is a whole chapter
 * body (~2 MB); 8 MB keeps headroom while turning a runaway payload into an
 * explicit JS exception instead of a silent truncation. */
#define HOST_CALL_MAX_BYTES (8u * 1024u * 1024u)

static double now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec * 1000.0 + (double)ts.tv_nsec / 1000000.0;
}

static char *xstrdup(const char *s) {
    if (s == NULL) return NULL;
    size_t n = strlen(s);
    char *p = (char *)malloc(n + 1);
    if (p != NULL) memcpy(p, s, n + 1);
    return p;
}

static char *js_to_cstr(JSContext *ctx, JSValue v, const char *fallback) {
    const char *s = JS_ToCString(ctx, v);
    if (s == NULL) {
        return xstrdup(fallback != NULL ? fallback : "");
    }
    char *out = xstrdup(s);
    JS_FreeCString(ctx, s);
    return out;
}

static char *js_prop_to_cstr(JSContext *ctx, JSValue obj, const char *name, const char *fallback) {
    if (!JS_IsObject(obj)) return xstrdup(fallback != NULL ? fallback : "");
    JSValue v = JS_GetPropertyStr(ctx, obj, name);
    char *out = js_to_cstr(ctx, v, fallback);
    JS_FreeValue(ctx, v);
    return out;
}

/* ------------------------------------------------------------- registries */

#define MAX_HOSTS_PER_ENGINE 16

typedef struct HostBinding {
    char *name;              /* global name visible to JS (L3) */
    napi_ref cb_ref;         /* the ArkTS invoke() function, kept alive */
    napi_env env;            /* env it was created on (thread scoped) */
    struct HostBinding *next;
} HostBinding;

typedef struct JsEngine {
    int handle;
    JSRuntime *rt;
    JSContext *ctx;
    char *prelude;           /* re-applied after resetRuntime() */
    /* interrupt state */
    double deadline_ms;      /* 0 == no deadline armed */
    int tripped;
    int interrupt_count;
    double trip_ms;
    int in_eval;
    int eval_depth;          /* nested (child context) eval depth */
    /* limits actually applied (reported by runtimeStats) */
    size_t memory_limit;
    size_t max_stack;
    /* L3 host object registry */
    HostBinding *hosts;
    int host_count;
    HostBinding *primary;    /* the binding __hostCall() dispatches to */
    int owner_tid;           /* thread that created the runtime (0 = unknown) */
    int host_calls;          /* successful __hostCall round trips */
    size_t host_max_in;      /* largest argument JSON seen */
    size_t host_max_out;     /* largest result JSON seen */
    struct JsEngine *next;
} JsEngine;

static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;
static JsEngine *g_engines = NULL;
static int g_next_handle = 1;

static JsEngine *engine_find(int handle) {
    JsEngine *e = g_engines;
    while (e != NULL) {
        if (e->handle == handle) return e;
        e = e->next;
    }
    return NULL;
}

/* Installs __hostCall/__hostStats on the JS global object (production L3 bridge). */
static int install_host_bridge(JSContext *ctx);
static int run_script_ctx(JSContext *ctx, const char *src, const char *filename);
/* Defined further down; the nested-eval path needs it to bootstrap a child ctx. */
static const char *DEFAULT_PRELUDE;

/* 上游 AnalyzeRule.evalJS 每次调用都进一个新的 Rhino Context，所以 java.getString('@js:..')
 * 可以嵌套；QuickJS 的等价物是同一 JSRuntime 上的子 JSContext。深度上限防御失控递归。 */
#define MAX_NESTED_EVAL 8

static void engine_free_hosts(JsEngine *e) {
    HostBinding *h = e->hosts;
    while (h != NULL) {
        HostBinding *next = h->next;
        if (h->name != NULL) free(h->name);
        if (h->cb_ref != NULL && h->env != NULL) {
            napi_delete_reference(h->env, h->cb_ref);
        }
        free(h);
        h = next;
    }
    e->hosts = NULL;
    e->primary = NULL;
    e->host_count = 0;
}

static void engine_destroy(JsEngine *e) {
    if (e->ctx != NULL) {
        JS_FreeContext(e->ctx);
        e->ctx = NULL;
    }
    if (e->rt != NULL) {
        JS_FreeRuntime(e->rt);
        e->rt = NULL;
    }
    if (e->prelude != NULL) {
        free(e->prelude);
        e->prelude = NULL;
    }
    engine_free_hosts(e);
    free(e);
}

/* ------------------------------------------------------------- interrupts */

static int engine_interrupt(JSRuntime *rt, void *opaque) {
    (void)rt;
    JsEngine *e = (JsEngine *)opaque;
    e->interrupt_count++;
    if (e->deadline_ms > 0 && now_ms() > e->deadline_ms) {
        if (!e->tripped) {
            e->tripped = 1;
            e->trip_ms = now_ms();
        }
        return 1;
    }
    return 0;
}

/* ------------------------------------------------------------ eval result */

typedef struct EvalOut {
    int ok;
    int interrupted;
    int interrupt_count;
    double elapsed_ms;
    double overrun_ms;
    char *value;         /* JS String(result) */
    char *value_kind;    /* undefined|null|string|number|boolean|array|object|function|symbol|bigint */
    char *value_json;    /* JSON.stringify(result) when possible, else NULL */
    char *error_name;
    char *error_message;
    char *error_stack;
    char *logs_json;     /* console.* capture, JSON array of strings */
    double memory_used;
} EvalOut;

static void eval_out_init(EvalOut *o) {
    memset(o, 0, sizeof(*o));
    o->overrun_ms = -1.0;
    o->memory_used = -1.0;
}

static void eval_out_free(EvalOut *o) {
    if (o->value) free(o->value);
    if (o->value_kind) free(o->value_kind);
    if (o->value_json) free(o->value_json);
    if (o->error_name) free(o->error_name);
    if (o->error_message) free(o->error_message);
    if (o->error_stack) free(o->error_stack);
    if (o->logs_json) free(o->logs_json);
    eval_out_init(o);
}

static void extract_exception(JSContext *ctx, JSValue exc, EvalOut *out) {
    if (JS_IsObject(exc)) {
        out->error_name = js_prop_to_cstr(ctx, exc, "name", "Error");
        out->error_message = js_prop_to_cstr(ctx, exc, "message", "");
        out->error_stack = js_prop_to_cstr(ctx, exc, "stack", "");
        if (out->error_message != NULL && out->error_message[0] == '\0') {
            free(out->error_message);
            out->error_message = js_to_cstr(ctx, exc, "");
        }
    } else {
        out->error_name = xstrdup("Error");
        out->error_message = js_to_cstr(ctx, exc, "");
        out->error_stack = xstrdup("");
    }
}

static const char *value_kind_of(JSContext *ctx, JSValue v) {
    if (JS_IsUndefined(v)) return "undefined";
    if (JS_IsNull(v)) return "null";
    if (JS_IsBool(v)) return "boolean";
    if (JS_IsNumber(v)) return "number";
    if (JS_IsString(v)) return "string";
    if (JS_IsFunction(ctx, v)) return "function";
    if (JS_IsArray(ctx, v)) return "array";
    if (JS_IsObject(v)) return "object";
    return "unknown";
}

/* bindings restore bookkeeping */
typedef struct SavedBinding {
    JSAtom atom;
    int existed;
    JSValue old_value;
} SavedBinding;

#define MAX_BINDINGS 32

/* Install bindingsJson (a JSON object) as globals; returns count in *out_n. */
static int install_bindings(JSContext *ctx, const char *bindings_json, SavedBinding *saved, int *out_n) {
    *out_n = 0;
    if (bindings_json == NULL || bindings_json[0] == '\0') return 0;
    JSValue parsed = JS_ParseJSON(ctx, bindings_json, strlen(bindings_json), "<bindings>");
    if (JS_IsException(parsed)) {
        JS_FreeValue(ctx, JS_GetException(ctx));
        return -1;
    }
    if (!JS_IsObject(parsed)) {
        JS_FreeValue(ctx, parsed);
        return -1;
    }
    JSPropertyEnum *tab = NULL;
    uint32_t plen = 0;
    int rc = 0;
    if (JS_GetOwnPropertyNames(ctx, &tab, &plen, parsed, JS_GPN_STRING_MASK | JS_GPN_ENUM_ONLY) < 0) {
        JS_FreeValue(ctx, parsed);
        return -1;
    }
    JSValue global = JS_GetGlobalObject(ctx);
    for (uint32_t i = 0; i < plen; i++) {
        JSAtom atom = tab[i].atom;
        const char *name = JS_AtomToCString(ctx, atom);
        JSValue val = JS_GetProperty(ctx, parsed, atom);
        if (name != NULL && *out_n < MAX_BINDINGS) {
            JSPropertyDescriptor desc;
            memset(&desc, 0, sizeof(desc));
            int had = JS_GetOwnProperty(ctx, &desc, global, atom);
            SavedBinding *s = &saved[*out_n];
            s->atom = JS_DupAtom(ctx, atom);
            if (had > 0) {
                s->existed = 1;
                s->old_value = desc.value; /* transfer ownership */
            } else {
                s->existed = 0;
                s->old_value = JS_UNDEFINED;
            }
            (*out_n)++;
            if (JS_SetProperty(ctx, global, atom, JS_DupValue(ctx, val)) < 0) {
                JS_FreeValue(ctx, JS_GetException(ctx));
                rc = -1;
            }
        }
        JS_FreeCString(ctx, name);
        JS_FreeValue(ctx, val);
        if (rc != 0) break;
    }
    JS_FreeValue(ctx, global);
    JS_FreePropertyEnum(ctx, tab, plen);
    JS_FreeValue(ctx, parsed);
    return rc;
}

static void restore_bindings(JSContext *ctx, SavedBinding *saved, int n) {
    if (n <= 0) return;
    JSValue global = JS_GetGlobalObject(ctx);
    for (int i = 0; i < n; i++) {
        if (saved[i].existed) {
            JS_SetProperty(ctx, global, saved[i].atom, saved[i].old_value); /* takes ownership */
        } else {
            JS_DeleteProperty(ctx, global, saved[i].atom, 0);
            JS_FreeValue(ctx, saved[i].old_value);
        }
        JS_FreeAtom(ctx, saved[i].atom);
    }
    JS_FreeValue(ctx, global);
}

/* Read and clear the console.* capture buffer. */
static char *take_logs(JSContext *ctx) {
    JSValue global = JS_GetGlobalObject(ctx);
    JSValue logs = JS_GetPropertyStr(ctx, global, "__jsEngineLogs");
    char *out = NULL;
    if (JS_IsArray(ctx, logs)) {
        JSValue json = JS_JSONStringify(ctx, logs, JS_UNDEFINED, JS_UNDEFINED);
        if (JS_IsException(json)) {
            JS_FreeValue(ctx, JS_GetException(ctx));
        } else if (JS_IsString(json)) {
            out = js_to_cstr(ctx, json, NULL);
        }
        JS_FreeValue(ctx, json);
        JS_SetPropertyStr(ctx, global, "__jsEngineLogs", JS_NewArray(ctx));
    }
    JS_FreeValue(ctx, logs);
    JS_FreeValue(ctx, global);
    return out;
}

/* 结果值 -> EvalOut（两条路径共用）。 */
static void fill_out_from_value(JSContext *ctx, JSValue v, EvalOut *out) {
    out->ok = 1;
    out->value_kind = xstrdup(value_kind_of(ctx, v));
    out->value = js_to_cstr(ctx, v, "");
    if (JS_IsUndefined(v) || JS_IsFunction(ctx, v)) {
        out->value_json = xstrdup("");
        return;
    }
    JSValue json = JS_JSONStringify(ctx, v, JS_UNDEFINED, JS_UNDEFINED);
    if (JS_IsException(json)) {
        JS_FreeValue(ctx, JS_GetException(ctx));
        out->value_json = xstrdup("");
    } else if (JS_IsUndefined(json)) {
        out->value_json = xstrdup("");
        JS_FreeValue(ctx, json);
    } else {
        out->value_json = js_to_cstr(ctx, json, "");
        JS_FreeValue(ctx, json);
    }
}

/* 嵌套求值：同一 JSRuntime 上新建子 JSContext（对齐上游"每次 evalJS 新开 Rhino Context"）。
 * - 子 context 有自己的 globals：不会污染外层规则的变量；
 * - runtime 的 interrupt handler 不变，所以外层 deadline 仍然约束整棵树；
 * - 不重置 deadline/tripped，避免内层把外层的超时状态清掉。 */
static void engine_eval_nested(JsEngine *e, const char *source, const char *bindings_json,
                               double timeout_ms, const char *filename, EvalOut *out) {
    eval_out_init(out);
    (void)timeout_ms;   /* 继承外层 deadline */
    if (e->ctx == NULL) {
        out->error_name = xstrdup("EngineError");
        out->error_message = xstrdup("runtime is not initialised");
        out->error_stack = xstrdup("");
        return;
    }
    if (e->eval_depth >= MAX_NESTED_EVAL) {
        char msg[128];
        snprintf(msg, sizeof(msg), "nested eval depth exceeds %d", MAX_NESTED_EVAL);
        out->error_name = xstrdup("EngineError");
        out->error_message = xstrdup(msg);
        out->error_stack = xstrdup("");
        return;
    }
    JSContext *child = JS_NewContext(e->rt);
    if (child == NULL) {
        out->error_name = xstrdup("EngineError");
        out->error_message = xstrdup("JS_NewContext failed for nested eval");
        out->error_stack = xstrdup("");
        return;
    }
    JS_SetContextOpaque(child, e);
    install_host_bridge(child);
    if (run_script_ctx(child, DEFAULT_PRELUDE, "<prelude>") < 0 ||
        (e->prelude != NULL && e->prelude[0] != '\0' &&
         run_script_ctx(child, e->prelude, "<prelude-owner>") < 0)) {
        JS_FreeContext(child);
        out->error_name = xstrdup("EngineError");
        out->error_message = xstrdup("nested eval prelude failed");
        out->error_stack = xstrdup("");
        return;
    }
    SavedBinding saved[MAX_BINDINGS];
    memset(saved, 0, sizeof(saved));
    int saved_n = 0;
    if (install_bindings(child, bindings_json, saved, &saved_n) < 0) {
        JS_FreeContext(child);
        out->error_name = xstrdup("EngineError");
        out->error_message = xstrdup("invalid bindings JSON");
        out->error_stack = xstrdup("");
        return;
    }
    size_t slen = source != NULL ? strlen(source) : 0;
    char *copy = (char *)malloc(slen + 1);
    if (copy == NULL) {
        JS_FreeContext(child);
        out->error_name = xstrdup("EngineError");
        out->error_message = xstrdup("out of memory copying source");
        out->error_stack = xstrdup("");
        return;
    }
    memcpy(copy, source != NULL ? source : "", slen + 1);
    e->eval_depth++;
    double t0 = now_ms();
    JSValue v = JS_Eval(child, copy, slen, filename != NULL ? filename : "<rule>",
                        JS_EVAL_TYPE_GLOBAL);
    double t1 = now_ms();
    e->eval_depth--;
    free(copy);
    out->elapsed_ms = t1 - t0;
    out->interrupted = e->tripped;
    out->interrupt_count = e->interrupt_count;
    if (JS_IsException(v)) {
        JSValue exc = JS_GetException(child);
        extract_exception(child, exc, out);
        JS_FreeValue(child, exc);
    } else {
        fill_out_from_value(child, v, out);
        JS_FreeValue(child, v);
    }
    restore_bindings(child, saved, saved_n);
    out->logs_json = take_logs(child);
    JS_FreeContext(child);
}

/* Core evaluation against an existing engine. */
static void engine_eval(JsEngine *e, const char *source, const char *bindings_json,
                        double timeout_ms, const char *filename, EvalOut *out) {
    eval_out_init(out);
    JSContext *ctx = e->ctx;
    if (ctx == NULL) {
        out->error_name = xstrdup("EngineError");
        out->error_message = xstrdup("runtime is not initialised");
        out->error_stack = xstrdup("");
        return;
    }
    if (e->in_eval) {
        /* 同 context 重入是真错误；嵌套走子 context（见 engine_eval_nested）。 */
        engine_eval_nested(e, source, bindings_json, timeout_ms, filename, out);
        return;
    }
    e->in_eval = 1;
    e->tripped = 0;
    e->interrupt_count = 0;
    e->trip_ms = 0;
    e->deadline_ms = timeout_ms > 0 ? now_ms() + timeout_ms : 0;

    SavedBinding saved[MAX_BINDINGS];
    memset(saved, 0, sizeof(saved));
    int saved_n = 0;
    if (install_bindings(ctx, bindings_json, saved, &saved_n) < 0) {
        out->error_name = xstrdup("EngineError");
        out->error_message = xstrdup("invalid bindings JSON");
        out->error_stack = xstrdup("");
        e->deadline_ms = 0;
        e->in_eval = 0;
        return;
    }

    /* PITFALL: never hand NAPI/ArkTS storage to JS_Eval — QuickJS may rewrite it. */
    size_t slen = source != NULL ? strlen(source) : 0;
    char *src_copy = (char *)malloc(slen + 1);
    if (src_copy == NULL) {
        restore_bindings(ctx, saved, saved_n);
        out->error_name = xstrdup("EngineError");
        out->error_message = xstrdup("out of memory copying source");
        out->error_stack = xstrdup("");
        e->deadline_ms = 0;
        e->in_eval = 0;
        return;
    }
    memcpy(src_copy, source != NULL ? source : "", slen + 1);

    double t0 = now_ms();
    JSValue v = JS_Eval(ctx, src_copy, slen, filename != NULL ? filename : "<rule>", JS_EVAL_TYPE_GLOBAL);
    double t1 = now_ms();
    free(src_copy);

    out->elapsed_ms = t1 - t0;
    out->interrupted = e->tripped;
    out->interrupt_count = e->interrupt_count;
    out->overrun_ms = e->tripped ? (e->trip_ms - e->deadline_ms) : -1.0;
    e->deadline_ms = 0;

    if (JS_IsException(v)) {
        JSValue exc = JS_GetException(ctx);
        extract_exception(ctx, exc, out);
        JS_FreeValue(ctx, exc);
    } else {
        fill_out_from_value(ctx, v, out);
        JS_FreeValue(ctx, v);
    }

    restore_bindings(ctx, saved, saved_n);
    out->logs_json = take_logs(ctx);

    JSMemoryUsage usage;
    memset(&usage, 0, sizeof(usage));
    JS_ComputeMemoryUsage(e->rt, &usage);
    out->memory_used = (double)usage.memory_used_size;

    e->in_eval = 0;
}

/* --------------------------------------------------------------- bootstrap */

static const char *DEFAULT_PRELUDE =
    "globalThis.__jsEngineLogs = [];"
    "(function(){"
    "  var push = function(level, args){"
    "    try {"
    "      var parts = [];"
    "      for (var i = 0; i < args.length; i++) {"
    "        var a = args[i];"
    "        parts.push(typeof a === 'string' ? a : (function(){ try { return JSON.stringify(a); } catch (e) { return String(a); } })());"
    "      }"
    "      var buf = globalThis.__jsEngineLogs;"
    "      if (buf.length >= 200) buf.shift();"
    "      buf.push(level + ': ' + parts.join(' '));"
    "    } catch (e) {}"
    "  };"
    "  globalThis.console = {"
    "    log: function(){ push('log', arguments); },"
    "    info: function(){ push('info', arguments); },"
    "    warn: function(){ push('warn', arguments); },"
    "    error: function(){ push('error', arguments); },"
    "    debug: function(){ push('debug', arguments); }"
    "  };"
    "})();";

/* Runs the built-in prelude (console capture) followed by the caller prelude (L3 stubs). */
static int run_script_ctx(JSContext *ctx, const char *src, const char *filename) {
    if (src == NULL || ctx == NULL) return 0;
    size_t n = strlen(src);
    char *buf = (char *)malloc(n + 1);
    if (buf == NULL) return -1;
    memcpy(buf, src, n + 1);
    JSValue v = JS_Eval(ctx, buf, n, filename, JS_EVAL_TYPE_GLOBAL);
    free(buf);
    if (JS_IsException(v)) {
        JS_FreeValue(ctx, JS_GetException(ctx));
        return -1;
    }
    JS_FreeValue(ctx, v);
    return 0;
}

static int run_script(JsEngine *e, const char *src, const char *filename) {
    return run_script_ctx(e->ctx, src, filename);
}

static int engine_bootstrap(JsEngine *e) {
    if (run_script(e, DEFAULT_PRELUDE, "<prelude>") < 0) return -1;
    if (e->prelude != NULL && e->prelude[0] != '\0') {
        if (run_script(e, e->prelude, "<prelude-owner>") < 0) return -1;
    }
    return 0;
}

static int engine_init_context(JsEngine *e) {
    e->ctx = JS_NewContext(e->rt);
    if (e->ctx == NULL) return -1;
    /* __hostCall() finds its engine through the context opaque pointer. */
    JS_SetContextOpaque(e->ctx, e);
    JS_SetInterruptHandler(e->rt, engine_interrupt, e);
    if (install_host_bridge(e->ctx) < 0) return -1;
    return engine_bootstrap(e);
}

/* -------------------------------------------------------------- NAPI glue */

static char *napi_take_string(napi_env env, napi_value v) {
    napi_valuetype t = napi_undefined;
    if (napi_typeof(env, v, &t) != napi_ok) return NULL;
    if (t == napi_undefined || t == napi_null) return NULL;
    size_t len = 0;
    if (napi_get_value_string_utf8(env, v, NULL, 0, &len) != napi_ok) return NULL;
    char *buf = (char *)malloc(len + 1);
    if (buf == NULL) return NULL;
    if (napi_get_value_string_utf8(env, v, buf, len + 1, &len) != napi_ok) {
        free(buf);
        return NULL;
    }
    return buf;
}

static double napi_take_double(napi_env env, napi_value v, double fallback) {
    napi_valuetype t = napi_undefined;
    if (napi_typeof(env, v, &t) != napi_ok || t != napi_number) return fallback;
    double d = fallback;
    napi_get_value_double(env, v, &d);
    return d;
}

static int32_t napi_take_int32(napi_env env, napi_value v, int32_t fallback) {
    napi_valuetype t = napi_undefined;
    if (napi_typeof(env, v, &t) != napi_ok || t != napi_number) return fallback;
    int32_t n = fallback;
    napi_get_value_int32(env, v, &n);
    return n;
}

static void set_str(napi_env env, napi_value obj, const char *key, const char *s) {
    napi_value v;
    napi_create_string_utf8(env, s != NULL ? s : "", NAPI_AUTO_LENGTH, &v);
    napi_set_named_property(env, obj, key, v);
}

static void set_bool(napi_env env, napi_value obj, const char *key, int b) {
    napi_value v;
    napi_get_boolean(env, b != 0, &v);
    napi_set_named_property(env, obj, key, v);
}

static void set_int(napi_env env, napi_value obj, const char *key, int64_t n) {
    napi_value v;
    napi_create_int64(env, n, &v);
    napi_set_named_property(env, obj, key, v);
}

static void set_double(napi_env env, napi_value obj, const char *key, double d) {
    napi_value v;
    napi_create_double(env, d, &v);
    napi_set_named_property(env, obj, key, v);
}

static napi_value eval_out_to_napi(napi_env env, EvalOut *out, int handle) {
    napi_value o;
    napi_create_object(env, &o);
    set_bool(env, o, "ok", out->ok);
    set_int(env, o, "handle", handle);
    set_str(env, o, "value", out->value != NULL ? out->value : "");
    set_str(env, o, "valueKind", out->value_kind != NULL ? out->value_kind : "");
    set_str(env, o, "valueJson", out->value_json != NULL ? out->value_json : "");
    set_bool(env, o, "interrupted", out->interrupted);
    set_double(env, o, "elapsedMs", out->elapsed_ms);
    set_double(env, o, "overrunMs", out->overrun_ms);
    set_int(env, o, "interruptCount", out->interrupt_count);
    set_str(env, o, "errorName", out->error_name != NULL ? out->error_name : "");
    set_str(env, o, "errorMessage", out->error_message != NULL ? out->error_message : "");
    set_str(env, o, "errorStack", out->error_stack != NULL ? out->error_stack : "");
    set_str(env, o, "logsJson", out->logs_json != NULL ? out->logs_json : "");
    set_double(env, o, "memoryUsedBytes", out->memory_used);
    return o;
}

/* ---------------------------------------------------------------- exports */

/* currentTid() -> OS thread id of the caller (evidence that JS runs off the UI thread). */
static napi_value CurrentTid(napi_env env, napi_callback_info info) {
    (void)info;
    napi_value out;
    napi_create_int64(env, (int64_t)syscall(SYS_gettid), &out);
    return out;
}

/* buildInfo() -> {quickjsVersion, buildDate, pointerSize} */
static napi_value BuildInfo(napi_env env, napi_callback_info info) {
    (void)info;
    napi_value o;
    napi_create_object(env, &o);
    set_str(env, o, "quickjsVersion", CONFIG_VERSION);
    set_str(env, o, "buildDate", __DATE__ " " __TIME__);
    set_int(env, o, "pointerSize", (int64_t)sizeof(void *));
    return o;
}

/*
 * createRuntime(memoryLimitMb: number, maxStackKb: number, prelude: string|null) -> number
 * Returns a handle > 0, or 0 on failure.
 */
static napi_value CreateRuntime(napi_env env, napi_callback_info info) {
    size_t argc = 3;
    napi_value argv[3] = {NULL, NULL, NULL};
    napi_get_cb_info(env, info, &argc, argv, NULL, NULL);
    double mem_mb = napi_take_double(env, argv[0], 32.0);
    double stack_kb = napi_take_double(env, argv[1], 512.0);
    char *prelude = napi_take_string(env, argv[2]);

    napi_value result;
    JsEngine *e = (JsEngine *)calloc(1, sizeof(JsEngine));
    if (e == NULL) {
        if (prelude != NULL) free(prelude);
        napi_create_int32(env, 0, &result);
        return result;
    }
    e->memory_limit = (size_t)(mem_mb * 1024.0 * 1024.0);
    e->max_stack = (size_t)(stack_kb * 1024.0);
    e->prelude = prelude;
    e->rt = JS_NewRuntime();
    if (e->rt == NULL) {
        engine_destroy(e);
        napi_create_int32(env, 0, &result);
        return result;
    }
    JS_SetMemoryLimit(e->rt, e->memory_limit);
    JS_SetMaxStackSize(e->rt, e->max_stack);
    if (engine_init_context(e) < 0) {
        engine_destroy(e);
        napi_create_int32(env, 0, &result);
        return result;
    }
    pthread_mutex_lock(&g_lock);
    e->handle = g_next_handle++;
    e->next = g_engines;
    g_engines = e;
    pthread_mutex_unlock(&g_lock);
    napi_create_int32(env, e->handle, &result);
    return result;
}

/* destroyRuntime(handle) -> boolean */
static napi_value DestroyRuntime(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value argv[1] = {NULL};
    napi_get_cb_info(env, info, &argc, argv, NULL, NULL);
    int32_t handle = napi_take_int32(env, argv[0], 0);
    JsEngine *found = NULL;
    pthread_mutex_lock(&g_lock);
    JsEngine **pp = &g_engines;
    while (*pp != NULL) {
        if ((*pp)->handle == handle) {
            found = *pp;
            *pp = found->next;
            break;
        }
        pp = &(*pp)->next;
    }
    pthread_mutex_unlock(&g_lock);
    napi_value result;
    if (found == NULL) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    engine_destroy(found);
    napi_get_boolean(env, true, &result);
    return result;
}

/*
 * evalInRuntime(handle, source, bindingsJson, timeoutMs, filename) -> EvalOut
 * Synchronous; the caller owns the thread (one thread per handle).
 */
static napi_value EvalInRuntime(napi_env env, napi_callback_info info) {
    size_t argc = 5;
    napi_value argv[5] = {NULL, NULL, NULL, NULL, NULL};
    napi_get_cb_info(env, info, &argc, argv, NULL, NULL);
    int32_t handle = napi_take_int32(env, argv[0], 0);
    char *source = napi_take_string(env, argv[1]);
    char *bindings = napi_take_string(env, argv[2]);
    double timeout_ms = napi_take_double(env, argv[3], 1000.0);
    char *filename = napi_take_string(env, argv[4]);

    EvalOut out;
    eval_out_init(&out);
    pthread_mutex_lock(&g_lock);
    JsEngine *e = engine_find(handle);
    pthread_mutex_unlock(&g_lock);
    if (e == NULL) {
        out.error_name = xstrdup("EngineError");
        out.error_message = xstrdup("unknown runtime handle");
        out.error_stack = xstrdup("");
    } else {
        engine_eval(e, source, bindings, timeout_ms, filename, &out);
    }
    napi_value o = eval_out_to_napi(env, &out, handle);
    eval_out_free(&out);
    if (source != NULL) free(source);
    if (bindings != NULL) free(bindings);
    if (filename != NULL) free(filename);
    return o;
}

/* evaluate(source, timeoutMs) -> EvalOut ; one-shot convenience runtime. */
static napi_value Evaluate(napi_env env, napi_callback_info info) {
    size_t argc = 2;
    napi_value argv[2] = {NULL, NULL};
    napi_get_cb_info(env, info, &argc, argv, NULL, NULL);
    char *source = napi_take_string(env, argv[0]);
    double timeout_ms = napi_take_double(env, argv[1], 1000.0);

    EvalOut out;
    eval_out_init(&out);
    JsEngine *e = (JsEngine *)calloc(1, sizeof(JsEngine));
    if (e == NULL) {
        out.error_name = xstrdup("EngineError");
        out.error_message = xstrdup("out of memory");
        out.error_stack = xstrdup("");
    } else {
        e->memory_limit = 32u * 1024u * 1024u;
        e->max_stack = 512u * 1024u;
        e->rt = JS_NewRuntime();
        if (e->rt == NULL || engine_init_context(e) < 0) {
            out.error_name = xstrdup("EngineError");
            out.error_message = xstrdup("failed to create runtime");
            out.error_stack = xstrdup("");
            engine_destroy(e);
        } else {
            engine_eval(e, source, NULL, timeout_ms, "<evaluate>", &out);
            engine_destroy(e);
        }
    }
    napi_value o = eval_out_to_napi(env, &out, 0);
    eval_out_free(&out);
    if (source != NULL) free(source);
    return o;
}

/* resetRuntime(handle) -> boolean ; drops the context (post-interrupt recovery) */
static napi_value ResetRuntime(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value argv[1] = {NULL};
    napi_get_cb_info(env, info, &argc, argv, NULL, NULL);
    int32_t handle = napi_take_int32(env, argv[0], 0);
    napi_value result;
    pthread_mutex_lock(&g_lock);
    JsEngine *e = engine_find(handle);
    pthread_mutex_unlock(&g_lock);
    if (e == NULL) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    /* Full runtime recreation: a context that hit the memory limit or was interrupted
     * mid-JS_Eval can leave the allocator accounting pinned at the ceiling, so reusing
     * the JSRuntime is not safe. Recovery is rare, so paying the 0.2 ms rebuild is fine. */
    if (e->ctx != NULL) {
        JS_FreeContext(e->ctx);
        e->ctx = NULL;
    }
    if (e->rt != NULL) {
        JS_FreeRuntime(e->rt);
        e->rt = NULL;
    }
    int ok = 0;
    e->rt = JS_NewRuntime();
    if (e->rt != NULL) {
        JS_SetMemoryLimit(e->rt, e->memory_limit);
        JS_SetMaxStackSize(e->rt, e->max_stack);
        ok = engine_init_context(e) == 0 ? 1 : 0;
    }
    napi_get_boolean(env, ok != 0, &result);
    return result;
}

/*
 * setHostObject(handle, name, callbacksObject) -> boolean
 *
 * L3 interface, deliberately not wired to JS yet: the registry keeps the ArkTS
 * callbacks object alive and reachable so the JS->NAPI trampoline (napi_call_function
 * from inside a QuickJS CFunction) can be added without touching the rest of the bridge.
 */
static napi_value SetHostObject(napi_env env, napi_callback_info info) {
    size_t argc = 3;
    napi_value argv[3] = {NULL, NULL, NULL};
    napi_get_cb_info(env, info, &argc, argv, NULL, NULL);
    int32_t handle = napi_take_int32(env, argv[0], 0);
    char *name = napi_take_string(env, argv[1]);
    napi_valuetype cb_type = napi_undefined;
    if (argv[2] != NULL) napi_typeof(env, argv[2], &cb_type);

    napi_value result;
    pthread_mutex_lock(&g_lock);
    JsEngine *e = engine_find(handle);
    pthread_mutex_unlock(&g_lock);
    if (e == NULL || name == NULL) {
        if (name != NULL) free(name);
        napi_get_boolean(env, false, &result);
        return result;
    }
    /* Contract: an object with invoke(method, argsJson). A bare function is
     * wrapped into { invoke: fn } so the call always has a receiver. */
    napi_value host_obj = NULL;
    if (cb_type == napi_function) {
        if (napi_create_object(env, &host_obj) == napi_ok) {
            napi_set_named_property(env, host_obj, "invoke", argv[2]);
        } else {
            host_obj = NULL;
        }
    } else if (cb_type == napi_object) {
        napi_value inv = NULL;
        if (napi_get_named_property(env, argv[2], "invoke", &inv) == napi_ok) {
            napi_valuetype it = napi_undefined;
            napi_typeof(env, inv, &it);
            if (it == napi_function) host_obj = argv[2];
        }
    }
    if (host_obj == NULL) {
        free(name);
        napi_get_boolean(env, false, &result);
        return result;
    }
    /* The env is thread scoped: binding from a foreign thread would abort the
     * process on the first call, so reject it here instead. */
    if (e->owner_tid == 0) e->owner_tid = cur_tid();
    if (e->owner_tid != cur_tid()) {
        free(name);
        napi_get_boolean(env, false, &result);
        return result;
    }
    if (e->host_count >= MAX_HOSTS_PER_ENGINE) {
        free(name);
        napi_get_boolean(env, false, &result);
        return result;
    }
    HostBinding *h = (HostBinding *)calloc(1, sizeof(HostBinding));
    if (h == NULL) {
        free(name);
        napi_get_boolean(env, false, &result);
        return result;
    }
    h->name = name;
    h->env = env;
    if (napi_create_reference(env, host_obj, 1, &h->cb_ref) != napi_ok) {
        free(h->name);
        free(h);
        napi_get_boolean(env, false, &result);
        return result;
    }
    h->next = e->hosts;
    e->hosts = h;
    e->primary = h;          /* last binding wins, matching the old "keep alive" semantics */
    e->host_count++;
    napi_get_boolean(env, true, &result);
    return result;
}

/* hostObjectNames(handle) -> string[] */
static napi_value HostObjectNames(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value argv[1] = {NULL};
    napi_get_cb_info(env, info, &argc, argv, NULL, NULL);
    int32_t handle = napi_take_int32(env, argv[0], 0);
    pthread_mutex_lock(&g_lock);
    JsEngine *e = engine_find(handle);
    pthread_mutex_unlock(&g_lock);
    napi_value arr;
    napi_create_array(env, &arr);
    if (e == NULL) return arr;
    uint32_t i = 0;
    for (HostBinding *h = e->hosts; h != NULL && i < MAX_HOSTS_PER_ENGINE; h = h->next) {
        napi_value s;
        napi_create_string_utf8(env, h->name, NAPI_AUTO_LENGTH, &s);
        napi_set_element(env, arr, i++, s);
    }
    return arr;
}

/* runtimeStats(handle) -> {...} */
static napi_value RuntimeStats(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value argv[1] = {NULL};
    napi_get_cb_info(env, info, &argc, argv, NULL, NULL);
    int32_t handle = napi_take_int32(env, argv[0], 0);
    napi_value o;
    napi_create_object(env, &o);
    pthread_mutex_lock(&g_lock);
    JsEngine *e = engine_find(handle);
    pthread_mutex_unlock(&g_lock);
    if (e == NULL) {
        set_str(env, o, "error", "unknown runtime handle");
        return o;
    }
    JSMemoryUsage usage;
    memset(&usage, 0, sizeof(usage));
    JS_ComputeMemoryUsage(e->rt, &usage);
    set_int(env, o, "handle", e->handle);
    set_double(env, o, "memoryLimitBytes", (double)e->memory_limit);
    set_double(env, o, "maxStackBytes", (double)e->max_stack);
    set_double(env, o, "mallocSizeBytes", (double)usage.malloc_size);
    set_double(env, o, "memoryUsedBytes", (double)usage.memory_used_size);
    set_int(env, o, "mallocCount", (int64_t)usage.malloc_count);
    set_int(env, o, "objCount", (int64_t)usage.obj_count);
    set_int(env, o, "strCount", (int64_t)usage.str_count);
    set_int(env, o, "shapeCount", (int64_t)usage.shape_count);
    set_int(env, o, "hostObjectCount", e->host_count);
    return o;
}

/* ======================================================================== */
/* L3 host bridge (production): JS -> QuickJS C function -> napi_call_function
 * -> ArkTS dispatcher -> back to JS, synchronously, on the calling thread.
 *
 * Contract: the ArkTS side must be an `invoke(method: string, argsJson: string): string`
 * function. It returns a JSON envelope ({"ok":true,"v":...} / {"ok":false,"e":{...}});
 * the JS side (globalThis.java) turns a failure envelope into a JS exception so
 * rule code sees the same class of error it sees upstream.
 *
 * Threads: NAPI envs are thread scoped. Measured on device, calling a captured
 * env+function from a foreign thread aborts the process, so setHostObject()
 * rejects a mismatched thread instead of letting the abort happen later.
 * ======================================================================== */

static JSValue host_throw(JSContext *ctx, const char *msg) {
    JSValue err = JS_NewError(ctx);
    if (JS_IsException(err)) return JS_EXCEPTION;
    JS_SetPropertyStr(ctx, err, "name", JS_NewString(ctx, "HostBridgeError"));
    JS_SetPropertyStr(ctx, err, "message", JS_NewString(ctx, msg != NULL ? msg : ""));
    return JS_Throw(ctx, err);
}

/* Converts a napi exception, if any, into a short text for the JS error message. */
static char *take_pending_exception(napi_env env) {
    bool pending = false;
    if (napi_is_exception_pending(env, &pending) != napi_ok || !pending) return NULL;
    napi_value exc = NULL;
    if (napi_get_and_clear_last_exception(env, &exc) != napi_ok || exc == NULL) return NULL;
    char *text = napi_take_string(env, exc);
    if (text == NULL) {
        /* Not a string-prone exception (e.g. an ArkTS Error): try message. */
        napi_value msg = NULL;
        if (napi_get_named_property(env, exc, "message", &msg) == napi_ok) {
            text = napi_take_string(env, msg);
        }
    }
    return text;
}

static JSValue host_call_cfunc(JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
    (void)this_val;
    JsEngine *e = (JsEngine *)JS_GetContextOpaque(ctx);
    if (e == NULL) return host_throw(ctx, "__hostCall: runtime context lost");
    HostBinding *b = e->primary;
    if (b == NULL || b->cb_ref == NULL || b->env == NULL) {
        return host_throw(ctx, "__hostCall: host object is not bound (call setHostObject first)");
    }
    if (argc < 2) return host_throw(ctx, "__hostCall(method, argsJson) needs 2 arguments");

    char *method = js_to_cstr(ctx, argv[0], "");
    char *args = js_to_cstr(ctx, argv[1], "");
    if (method == NULL || args == NULL) {
        free(method);
        free(args);
        return host_throw(ctx, "__hostCall: out of memory");
    }
    size_t in_bytes = strlen(args);
    if (in_bytes > HOST_CALL_MAX_BYTES) {
        char msg[192];
        snprintf(msg, sizeof(msg),
                 "__hostCall('%s'): argument payload %lu bytes exceeds the %u byte limit",
                 method, (unsigned long)in_bytes, (unsigned)HOST_CALL_MAX_BYTES);
        free(method);
        free(args);
        return host_throw(ctx, msg);
    }

    /* The binding is an object with invoke(); call it as a method so ArkTS sees
     * a proper `this` (a bare function call gives this === undefined). */
    napi_value host_obj = NULL;
    napi_value fn = NULL;
    napi_status s = napi_get_reference_value(b->env, b->cb_ref, &host_obj);
    if (s == napi_ok) {
        s = napi_get_named_property(b->env, host_obj, "invoke", &fn);
    }
    if (s != napi_ok) {
        char msg[192];
        snprintf(msg, sizeof(msg), "__hostCall('%s'): resolve invoke() failed, napi status=%d",
                 method, (int)s);
        free(method);
        free(args);
        return host_throw(ctx, msg);
    }
    napi_value n_method = NULL;
    napi_value n_args = NULL;
    s = napi_create_string_utf8(b->env, method, NAPI_AUTO_LENGTH, &n_method);
    if (s == napi_ok) {
        s = napi_create_string_utf8(b->env, args, NAPI_AUTO_LENGTH, &n_args);
    }
    if (s != napi_ok) {
        char msg[192];
        snprintf(msg, sizeof(msg), "__hostCall('%s'): napi_create_string_utf8 status=%d",
                 method, (int)s);
        free(method);
        free(args);
        return host_throw(ctx, msg);
    }

    napi_value cargs[2];
    napi_value ret = NULL;
    cargs[0] = n_method;
    cargs[1] = n_args;
    s = napi_call_function(b->env, host_obj, fn, 2, cargs, &ret);
    if (s != napi_ok) {
        char *exc = take_pending_exception(b->env);
        char msg[1024];
        snprintf(msg, sizeof(msg), "__hostCall('%s'): ArkTS invoke() failed, napi status=%d%s%s",
                 method, (int)s, exc != NULL ? ", exception: " : "",
                 exc != NULL ? exc : "");
        free(exc);
        free(method);
        free(args);
        return host_throw(ctx, msg);
    }

    char *res = napi_take_string(b->env, ret);
    size_t out_bytes = res != NULL ? strlen(res) : 0;
    if (out_bytes > HOST_CALL_MAX_BYTES) {
        char msg[192];
        snprintf(msg, sizeof(msg),
                 "__hostCall('%s'): result payload %lu bytes exceeds the %u byte limit",
                 method, (unsigned long)out_bytes, (unsigned)HOST_CALL_MAX_BYTES);
        free(res);
        free(method);
        free(args);
        return host_throw(ctx, msg);
    }
    e->host_calls++;
    if (in_bytes > e->host_max_in) e->host_max_in = in_bytes;
    if (out_bytes > e->host_max_out) e->host_max_out = out_bytes;
    JSValue v = JS_NewString(ctx, res != NULL ? res : "");
    free(res);
    free(method);
    free(args);
    return v;
}

/* __hostStats() -> {bound, calls, maxIn, maxOut} (diagnostics only). */
static JSValue host_stats_cfunc(JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
    (void)this_val;
    (void)argc;
    (void)argv;
    JsEngine *e = (JsEngine *)JS_GetContextOpaque(ctx);
    JSValue o = JS_NewObject(ctx);
    if (JS_IsException(o)) return o;
    int bound = (e != NULL && e->primary != NULL && e->primary->cb_ref != NULL) ? 1 : 0;
    JS_SetPropertyStr(ctx, o, "bound", JS_NewBool(ctx, bound));
    JS_SetPropertyStr(ctx, o, "calls", JS_NewInt32(ctx, e != NULL ? e->host_calls : 0));
    JS_SetPropertyStr(ctx, o, "maxIn",
                      JS_NewInt64(ctx, e != NULL ? (int64_t)e->host_max_in : 0));
    JS_SetPropertyStr(ctx, o, "maxOut",
                      JS_NewInt64(ctx, e != NULL ? (int64_t)e->host_max_out : 0));
    return o;
}

/* ======================================================================== */
/* L3 C 类（加密）：OH 原生 crypto（libohcrypto.so），同步 C 接口。
 *
 * 为什么在这儿而不是 ArkTS：@kit.CryptoArchitectureKit 的 JS API 全是 async
 * （update/doFinal 返回 Promise），而 JS->宿主回调必须同步返回；在 Worker 里
 * await 会把正在执行 JS 的线程让出去。原生这层是同步 C，直接算完返回。
 *
 * 为什么 dlopen：libohcrypto.so 不在应用的默认依赖里，直接从 SDK sysroot 链接
 * 会让整个 HAP 在缺库时加载失败（所有 JS 书源一起废）。这里用 dlopen 惰性解析，
 * 缺库时给 JS 一个明确的 CryptoUnavailableError，其它功能不受影响。
 *
 * 语义对齐 SymmetricCryptoAndroid.kt：
 *  - transformation 无 '/' 时补 "/ECB/PKCS5Padding"
 *  - key 算法取 transformation 的第一段
 *  - DES 用 3DES 等 key 退化（K|K|K），逐字节等价于单 DES
 *  - ECB 忽略 IV；非 ECB 用 IV
 *  - DES>8 / DESede>24 截断（normalizedKey）
 * ======================================================================== */

#include "CryptoArchitectureKit/crypto_sym_cipher.h"
#include "CryptoArchitectureKit/crypto_sym_key.h"

typedef OH_Crypto_ErrCode (*fn_symkeygen_create)(const char *, OH_CryptoSymKeyGenerator **);
typedef OH_Crypto_ErrCode (*fn_symkeygen_convert)(OH_CryptoSymKeyGenerator *, const Crypto_DataBlob *, OH_CryptoSymKey **);
typedef void (*fn_symkeygen_destroy)(OH_CryptoSymKeyGenerator *);
typedef void (*fn_symkey_destroy)(OH_CryptoSymKey *);
typedef OH_Crypto_ErrCode (*fn_symcipher_create)(const char *, OH_CryptoSymCipher **);
typedef OH_Crypto_ErrCode (*fn_symcipher_init)(OH_CryptoSymCipher *, Crypto_CipherMode, OH_CryptoSymKey *, OH_CryptoSymCipherParams *);
typedef OH_Crypto_ErrCode (*fn_symcipher_update)(OH_CryptoSymCipher *, Crypto_DataBlob *, Crypto_DataBlob *);
typedef OH_Crypto_ErrCode (*fn_symcipher_final)(OH_CryptoSymCipher *, Crypto_DataBlob *, Crypto_DataBlob *);
typedef void (*fn_symcipher_destroy)(OH_CryptoSymCipher *);
typedef OH_Crypto_ErrCode (*fn_params_create)(OH_CryptoSymCipherParams **);
typedef OH_Crypto_ErrCode (*fn_params_set)(OH_CryptoSymCipherParams *, CryptoSymCipher_ParamType, Crypto_DataBlob *);
typedef void (*fn_params_destroy)(OH_CryptoSymCipherParams *);
typedef void (*fn_free_blob)(Crypto_DataBlob *);

typedef struct CryptoSyms {
    int loaded;              /* 0 = 未尝试, 1 = 成功, -1 = 失败 */
    char error[256];
    void *lib;
    fn_symkeygen_create keygen_create;
    fn_symkeygen_convert keygen_convert;
    fn_symkeygen_destroy keygen_destroy;
    fn_symkey_destroy key_destroy;
    fn_symcipher_create cipher_create;
    fn_symcipher_init cipher_init;
    fn_symcipher_update cipher_update;
    fn_symcipher_final cipher_final;
    fn_symcipher_destroy cipher_destroy;
    fn_params_create params_create;
    fn_params_set params_set;
    fn_params_destroy params_destroy;
    fn_free_blob free_blob;
} CryptoSyms;

static CryptoSyms g_crypto;
static pthread_mutex_t g_crypto_lock = PTHREAD_MUTEX_INITIALIZER;

/* 句柄表是"参数缓存"，不是活对象表：每次加解密都会新建 OH cipher，
 * 所以相同 (transformation,key,iv) 直接复用同一个 id。规则通常每个字段建一次
 * createSymmetricCrypto(...)，复用能把句柄数压到很小。
 * 表满时回收最久未用的槽位（id 会指向新参数，见文档的说明）。 */
#define MAX_CIPHERS 256
typedef struct SymCipherSlot {
    int used;
    char algo[96];        /* OH 算法名，如 "AES128|CBC|PKCS7" */
    char key_algo[16];    /* "AES128" / "AES192" / "AES256" / "3DES192" */
    unsigned char key[64];
    size_t key_len;
    unsigned char iv[32];
    size_t iv_len;
    unsigned long last_used;
} SymCipherSlot;

static SymCipherSlot g_ciphers[MAX_CIPHERS];
static int g_cipher_next = 1;
static unsigned long g_cipher_tick = 0;

static int crypto_load(void) {
    pthread_mutex_lock(&g_crypto_lock);
    if (g_crypto.loaded != 0) {
        int rc = g_crypto.loaded;
        pthread_mutex_unlock(&g_crypto_lock);
        return rc;
    }
    g_crypto.loaded = -1;
    /* 名字与路径都试：设备上 libohcrypto.so 可能只在 system 的私有路径里。 */
    const char *candidates[] = {"libohcrypto.so", "/system/lib64/libohcrypto.so",
                                "/system/lib64/platformsdk/libohcrypto.so", NULL};
    for (int i = 0; candidates[i] != NULL; i++) {
        g_crypto.lib = dlopen(candidates[i], RTLD_NOW | RTLD_LOCAL);
        if (g_crypto.lib != NULL) break;
        snprintf(g_crypto.error, sizeof(g_crypto.error), "%s: %s",
                 candidates[i], dlerror() != NULL ? dlerror() : "dlopen failed");
    }
    if (g_crypto.lib == NULL) {
        pthread_mutex_unlock(&g_crypto_lock);
        return -1;
    }
#define RESOLVE(field, name)                                                          \
    do {                                                                              \
        *(void **)(&g_crypto.field) = dlsym(g_crypto.lib, name);                       \
        if (g_crypto.field == NULL) {                                                  \
            snprintf(g_crypto.error, sizeof(g_crypto.error), "missing symbol %s", name); \
            dlclose(g_crypto.lib);                                                     \
            g_crypto.lib = NULL;                                                       \
            pthread_mutex_unlock(&g_crypto_lock);                                      \
            return -1;                                                                 \
        }                                                                              \
    } while (0)
    RESOLVE(keygen_create, "OH_CryptoSymKeyGenerator_Create");
    RESOLVE(keygen_convert, "OH_CryptoSymKeyGenerator_Convert");
    RESOLVE(keygen_destroy, "OH_CryptoSymKeyGenerator_Destroy");
    RESOLVE(key_destroy, "OH_CryptoSymKey_Destroy");
    RESOLVE(cipher_create, "OH_CryptoSymCipher_Create");
    RESOLVE(cipher_init, "OH_CryptoSymCipher_Init");
    RESOLVE(cipher_update, "OH_CryptoSymCipher_Update");
    RESOLVE(cipher_final, "OH_CryptoSymCipher_Final");
    RESOLVE(cipher_destroy, "OH_CryptoSymCipher_Destroy");
    RESOLVE(params_create, "OH_CryptoSymCipherParams_Create");
    RESOLVE(params_set, "OH_CryptoSymCipherParams_SetParam");
    RESOLVE(params_destroy, "OH_CryptoSymCipherParams_Destroy");
    RESOLVE(free_blob, "OH_Crypto_FreeDataBlob");
#undef RESOLVE
    g_crypto.loaded = 1;
    g_crypto.error[0] = '\0';
    pthread_mutex_unlock(&g_crypto_lock);
    return 1;
}

/* JS 数组（有符号 byte）-> 紧凑字节缓冲 */
static int js_array_to_bytes(JSContext *ctx, JSValueConst v, unsigned char *out, size_t cap, size_t *out_len) {
    *out_len = 0;
    if (JS_IsUndefined(v) || JS_IsNull(v)) return 0;
    if (!JS_IsArray(ctx, v)) return -1;
    JSValue len_v = JS_GetPropertyStr(ctx, v, "length");
    int64_t len = 0;
    JS_ToInt64(ctx, &len, len_v);
    JS_FreeValue(ctx, len_v);
    if (len < 0 || (size_t)len > cap) return -1;
    for (int64_t i = 0; i < len; i++) {
        JSValue item = JS_GetPropertyUint32(ctx, v, (uint32_t)i);
        int32_t b = 0;
        JS_ToInt32(ctx, &b, item);
        JS_FreeValue(ctx, item);
        out[i] = (unsigned char)(b & 0xFF);
    }
    *out_len = (size_t)len;
    return 0;
}

static JSValue bytes_to_js_array(JSContext *ctx, const unsigned char *data, size_t len) {
    JSValue arr = JS_NewArray(ctx);
    if (JS_IsException(arr)) return arr;
    for (size_t i = 0; i < len; i++) {
        int v = data[i] > 127 ? (int)data[i] - 256 : (int)data[i];
        JS_SetPropertyUint32(ctx, arr, (uint32_t)i, JS_NewInt32(ctx, v));
    }
    return arr;
}

static JSValue crypto_throw(JSContext *ctx, const char *name, const char *msg) {
    JSValue err = JS_NewError(ctx);
    if (JS_IsException(err)) return JS_EXCEPTION;
    JS_SetPropertyStr(ctx, err, "name", JS_NewString(ctx, name));
    JS_SetPropertyStr(ctx, err, "message", JS_NewString(ctx, msg));
    return JS_Throw(ctx, err);
}

/* __cryptoInfo() -> {loaded, error} —— 探针/自检用 */
static JSValue crypto_info_cfunc(JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
    (void)this_val;
    (void)argc;
    (void)argv;
    int rc = crypto_load();
    JSValue o = JS_NewObject(ctx);
    JS_SetPropertyStr(ctx, o, "loaded", JS_NewBool(ctx, rc == 1));
    JS_SetPropertyStr(ctx, o, "error", JS_NewString(ctx, g_crypto.error));
    JS_SetPropertyStr(ctx, o, "path", JS_NewString(ctx, g_crypto.lib != NULL ? "libohcrypto.so" : ""));
    return o;
}

/* transformation -> OH 算法名 + key 算法名。语义见 SymmetricCryptoAndroid.kt */
static int parse_transformation(const char *transformation, size_t key_len,
                                char *algo_out, size_t algo_cap,
                                char *key_algo_out, size_t key_algo_cap,
                                char *err, size_t err_cap) {
    char buf[128];
    snprintf(buf, sizeof(buf), "%s", transformation != NULL ? transformation : "");
    for (char *p = buf; *p; p++) {
        if (*p == ' ') { *p = '\0'; break; }  /* "AES/CBC/PKCS5Padding" 之后可能有描述 */
    }
    if (strchr(buf, '/') == NULL) {
        snprintf(buf, sizeof(buf), "%s/ECB/PKCS5Padding", buf);
    }
    char *algo = buf;
    char *mode = strchr(buf, '/');
    if (mode == NULL) {
        snprintf(err, err_cap, "invalid transformation: %s", transformation);
        return -1;
    }
    *mode = '\0';
    mode++;
    char *pad = strchr(mode, '/');
    if (pad == NULL) {
        snprintf(err, err_cap, "invalid transformation: %s", transformation);
        return -1;
    }
    *pad = '\0';
    pad++;

    const char *key_algo = NULL;
    unsigned char pad_name[32];
    if (strcasecmp(algo, "AES") == 0) {
        if (key_len == 16) key_algo = "AES128";
        else if (key_len == 24) key_algo = "AES192";
        else if (key_len == 32) key_algo = "AES256";
        else {
            snprintf(err, err_cap, "AES key must be 16/24/32 bytes, got %lu",
                     (unsigned long)key_len);
            return -1;
        }
    } else if (strcasecmp(algo, "DESede") == 0 || strcasecmp(algo, "TripleDES") == 0 ||
               strcasecmp(algo, "3DES") == 0) {
        if (key_len != 24) {
            snprintf(err, err_cap, "DESede key must be 24 bytes after truncation, got %lu",
                     (unsigned long)key_len);
            return -1;
        }
        key_algo = "3DES192";
    } else if (strcasecmp(algo, "DES") == 0) {
        if (key_len != 8) {
            snprintf(err, err_cap, "DES key must be 8 bytes after truncation, got %lu",
                     (unsigned long)key_len);
            return -1;
        }
        key_algo = "3DES192";   /* K|K|K 退化，见 __cipherCreate */
    } else {
        snprintf(err, err_cap, "unsupported key algorithm: %s", algo);
        return -1;
    }

    if (strcasecmp(pad, "PKCS5Padding") == 0 || strcasecmp(pad, "PKCS7Padding") == 0) {
        snprintf((char *)pad_name, sizeof(pad_name), "PKCS7");
    } else if (strcasecmp(pad, "NoPadding") == 0) {
        snprintf((char *)pad_name, sizeof(pad_name), "NoPadding");
    } else {
        snprintf(err, err_cap, "unsupported padding: %s", pad);
        return -1;
    }
    snprintf(algo_out, algo_cap, "%s|%s|%s", key_algo, mode, pad_name);
    snprintf(key_algo_out, key_algo_cap, "%s", key_algo);
    return 0;
}

/* __cipherCreate(transformation, keyArray, ivArray|null) -> id */
static JSValue cipher_create_cfunc(JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
    (void)this_val;
    if (crypto_load() != 1) {
        char msg[300];
        snprintf(msg, sizeof(msg), "crypto unavailable: %s", g_crypto.error);
        return crypto_throw(ctx, "CryptoUnavailableError", msg);
    }
    char *transformation = js_to_cstr(ctx, argc > 0 ? argv[0] : JS_UNDEFINED, "");
    unsigned char key[64];
    size_t key_len = 0;
    if (js_array_to_bytes(ctx, argc > 1 ? argv[1] : JS_UNDEFINED, key, sizeof(key), &key_len) < 0) {
        free(transformation);
        return crypto_throw(ctx, "IllegalArgumentException", "key must be a byte array");
    }
    unsigned char iv[32];
    size_t iv_len = 0;
    if (argc > 2 && js_array_to_bytes(ctx, argv[2], iv, sizeof(iv), &iv_len) < 0) {
        free(transformation);
        return crypto_throw(ctx, "IllegalArgumentException", "iv must be a byte array");
    }

    /* normalizedKey：DES>8 / DESede>24 截断（上游行为） */
    unsigned char normalized[64];
    size_t nlen = key_len;
    memcpy(normalized, key, key_len <= sizeof(normalized) ? key_len : sizeof(normalized));
    char upper[128];
    snprintf(upper, sizeof(upper), "%s", transformation);
    for (char *p = upper; *p; p++) {
        if (*p >= 'a' && *p <= 'z') *p = (char)(*p - 32);
    }
    if (strncmp(upper, "DES/", 4) == 0 && nlen > 8) nlen = 8;
    if ((strncmp(upper, "DESEDE/", 7) == 0 || strncmp(upper, "TRIPLEDES/", 10) == 0 ||
         strncmp(upper, "3DES/", 5) == 0) && nlen > 24) nlen = 24;

    char algo[96];
    char key_algo[16];
    char err[192];
    if (parse_transformation(transformation, nlen, algo, sizeof(algo), key_algo, sizeof(key_algo),
                             err, sizeof(err)) < 0) {
        free(transformation);
        return crypto_throw(ctx, "IllegalArgumentException", err);
    }
    /* DES -> 3DES 等 key：K|K|K */
    unsigned char final_key[64];
    size_t final_len = nlen;
    memcpy(final_key, normalized, nlen);
    if (strcasecmp(key_algo, "3DES192") == 0 && nlen == 8) {
        memcpy(final_key + 8, normalized, 8);
        memcpy(final_key + 16, normalized, 8);
        final_len = 24;
    }

    g_cipher_tick++;
    int slot = -1;
    for (int i = 0; i < MAX_CIPHERS; i++) {
        SymCipherSlot *cand = &g_ciphers[i];
        if (!cand->used) { if (slot < 0) slot = i; continue; }
        /* 相同参数直接复用，避免规则反复建同参数句柄把表撑满 */
        if (cand->key_len == final_len && cand->iv_len == (iv_len <= sizeof(cand->iv) ? iv_len : 0) &&
            strcmp(cand->algo, algo) == 0 && memcmp(cand->key, final_key, final_len) == 0 &&
            memcmp(cand->iv, iv, (iv_len <= sizeof(cand->iv) ? iv_len : 0)) == 0) {
            cand->last_used = g_cipher_tick;
            free(transformation);
            return JS_NewInt32(ctx, g_cipher_next + i);
        }
    }
    if (slot < 0) {
        /* 表满：回收最久未用的槽位 */
        unsigned long oldest = (unsigned long)-1;
        for (int i = 0; i < MAX_CIPHERS; i++) {
            if (g_ciphers[i].used && g_ciphers[i].last_used < oldest) {
                oldest = g_ciphers[i].last_used;
                slot = i;
            }
        }
    }
    if (slot < 0) {
        free(transformation);
        return crypto_throw(ctx, "IllegalStateException", "cipher table exhausted");
    }
    SymCipherSlot *s = &g_ciphers[slot];
    memset(s, 0, sizeof(*s));
    s->used = 1;
    s->last_used = g_cipher_tick;
    snprintf(s->algo, sizeof(s->algo), "%s", algo);
    snprintf(s->key_algo, sizeof(s->key_algo), "%s", key_algo);
    memcpy(s->key, final_key, final_len);
    s->key_len = final_len;
    memcpy(s->iv, iv, iv_len <= sizeof(s->iv) ? iv_len : sizeof(s->iv));
    s->iv_len = iv_len;
    free(transformation);
    return JS_NewInt32(ctx, g_cipher_next + slot);
}

static SymCipherSlot *cipher_slot_of(int id) {
    int slot = id - g_cipher_next;
    if (slot < 0 || slot >= MAX_CIPHERS) return NULL;
    if (!g_ciphers[slot].used) return NULL;
    return &g_ciphers[slot];
}

/* __cipherSetIv(id, ivArray) */
static JSValue cipher_setiv_cfunc(JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
    (void)this_val;
    int32_t id = 0;
    if (argc > 0) JS_ToInt32(ctx, &id, argv[0]);
    SymCipherSlot *s = cipher_slot_of(id);
    if (s == NULL) return crypto_throw(ctx, "IllegalStateException", "unknown cipher handle");
    unsigned char iv[32];
    size_t iv_len = 0;
    if (js_array_to_bytes(ctx, argc > 1 ? argv[1] : JS_UNDEFINED, iv, sizeof(iv), &iv_len) < 0) {
        return crypto_throw(ctx, "IllegalArgumentException", "iv must be a byte array");
    }
    memcpy(s->iv, iv, iv_len <= sizeof(s->iv) ? iv_len : sizeof(s->iv));
    s->iv_len = iv_len;
    return JS_UNDEFINED;
}

/* __cipherFree(id) */
static JSValue cipher_free_cfunc(JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
    (void)this_val;
    int32_t id = 0;
    if (argc > 0) JS_ToInt32(ctx, &id, argv[0]);
    SymCipherSlot *s = cipher_slot_of(id);
    if (s != NULL) s->used = 0;
    return JS_UNDEFINED;
}

/* __cipherDo(id, isDecrypt, dataArray) -> byte array */
static JSValue cipher_do_cfunc(JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
    (void)this_val;
    int32_t id = 0;
    int32_t decrypt = 0;
    if (argc > 0) JS_ToInt32(ctx, &id, argv[0]);
    if (argc > 1) JS_ToInt32(ctx, &decrypt, argv[1]);
    SymCipherSlot *s = cipher_slot_of(id);
    if (s == NULL) return crypto_throw(ctx, "IllegalStateException", "unknown cipher handle");
    if (crypto_load() != 1) {
        char msg[300];
        snprintf(msg, sizeof(msg), "crypto unavailable: %s", g_crypto.error);
        return crypto_throw(ctx, "CryptoUnavailableError", msg);
    }
    size_t cap = 64 * 1024 * 1024;
    unsigned char *in_bytes = (unsigned char *)malloc(cap);
    if (in_bytes == NULL) return crypto_throw(ctx, "IllegalStateException", "out of memory");
    size_t in_len = 0;
    if (js_array_to_bytes(ctx, argc > 2 ? argv[2] : JS_UNDEFINED, in_bytes, cap, &in_len) < 0) {
        free(in_bytes);
        return crypto_throw(ctx, "IllegalArgumentException", "data must be a byte array");
    }

    OH_CryptoSymKeyGenerator *gen = NULL;
    OH_CryptoSymKey *key = NULL;
    OH_CryptoSymCipher *cipher = NULL;
    OH_CryptoSymCipherParams *params = NULL;
    Crypto_DataBlob key_blob = {s->key, s->key_len};
    Crypto_DataBlob in_blob = {in_bytes, in_len};
    Crypto_DataBlob out1 = {NULL, 0};
    Crypto_DataBlob out2 = {NULL, 0};
    unsigned char *result = NULL;
    size_t result_len = 0;
    char err[256];
    err[0] = '\0';

    OH_Crypto_ErrCode rc = g_crypto.keygen_create(s->key_algo, &gen);
    if (rc != CRYPTO_SUCCESS) {
        snprintf(err, sizeof(err), "OH_CryptoSymKeyGenerator_Create(%s) rc=%d", s->key_algo, (int)rc);
        goto done;
    }
    rc = g_crypto.keygen_convert(gen, &key_blob, &key);
    if (rc != CRYPTO_SUCCESS) {
        snprintf(err, sizeof(err), "OH_CryptoSymKeyGenerator_Convert rc=%d", (int)rc);
        goto done;
    }
    rc = g_crypto.cipher_create(s->algo, &cipher);
    if (rc != CRYPTO_SUCCESS) {
        snprintf(err, sizeof(err), "OH_CryptoSymCipher_Create(%s) rc=%d (unsupported algorithm)",
                 s->algo, (int)rc);
        goto done;
    }
    if (s->iv_len > 0 && strstr(s->algo, "ECB") == NULL) {
        Crypto_DataBlob iv_blob = {s->iv, s->iv_len};
        rc = g_crypto.params_create(&params);
        if (rc == CRYPTO_SUCCESS) {
            rc = g_crypto.params_set(params, CRYPTO_IV_DATABLOB, &iv_blob);
        }
        if (rc != CRYPTO_SUCCESS) {
            snprintf(err, sizeof(err), "cipher params(iv) rc=%d", (int)rc);
            goto done;
        }
    }
    rc = g_crypto.cipher_init(cipher, decrypt ? CRYPTO_DECRYPT_MODE : CRYPTO_ENCRYPT_MODE, key, params);
    if (rc != CRYPTO_SUCCESS) {
        snprintf(err, sizeof(err), "OH_CryptoSymCipher_Init rc=%d", (int)rc);
        goto done;
    }
    rc = g_crypto.cipher_update(cipher, &in_blob, &out1);
    if (rc != CRYPTO_SUCCESS) {
        snprintf(err, sizeof(err), "OH_CryptoSymCipher_Update rc=%d", (int)rc);
        goto done;
    }
    rc = g_crypto.cipher_final(cipher, NULL, &out2);
    if (rc != CRYPTO_SUCCESS) {
        snprintf(err, sizeof(err), "OH_CryptoSymCipher_Final rc=%d (bad padding or wrong key)", (int)rc);
        goto done;
    }
    result_len = out1.len + out2.len;
    result = (unsigned char *)malloc(result_len > 0 ? result_len : 1);
    if (result == NULL) {
        snprintf(err, sizeof(err), "out of memory");
        goto done;
    }
    if (out1.len > 0) memcpy(result, out1.data, out1.len);
    if (out2.len > 0) memcpy(result + out1.len, out2.data, out2.len);

done:
    if (out1.data != NULL) g_crypto.free_blob(&out1);
    if (out2.data != NULL) g_crypto.free_blob(&out2);
    if (params != NULL) g_crypto.params_destroy(params);
    if (cipher != NULL) g_crypto.cipher_destroy(cipher);
    if (key != NULL) g_crypto.key_destroy(key);
    if (gen != NULL) g_crypto.keygen_destroy(gen);
    free(in_bytes);
    if (err[0] != '\0') {
        free(result);
        return crypto_throw(ctx, "GeneralSecurityException", err);
    }
    JSValue arr = bytes_to_js_array(ctx, result, result_len);
    free(result);
    return arr;
}

static int install_host_bridge(JSContext *ctx) {
    JSValue global = JS_GetGlobalObject(ctx);
    if (JS_IsException(global)) return -1;
    int rc = JS_SetPropertyStr(ctx, global, "__hostCall",
                               JS_NewCFunction(ctx, host_call_cfunc, "__hostCall", 2));
    if (rc >= 0) {
        rc = JS_SetPropertyStr(ctx, global, "__hostStats",
                               JS_NewCFunction(ctx, host_stats_cfunc, "__hostStats", 0));
    }
    if (rc >= 0) {
        rc = JS_SetPropertyStr(ctx, global, "__cryptoInfo",
                               JS_NewCFunction(ctx, crypto_info_cfunc, "__cryptoInfo", 0));
    }
    if (rc >= 0) {
        rc = JS_SetPropertyStr(ctx, global, "__cipherCreate",
                               JS_NewCFunction(ctx, cipher_create_cfunc, "__cipherCreate", 3));
    }
    if (rc >= 0) {
        rc = JS_SetPropertyStr(ctx, global, "__cipherSetIv",
                               JS_NewCFunction(ctx, cipher_setiv_cfunc, "__cipherSetIv", 2));
    }
    if (rc >= 0) {
        rc = JS_SetPropertyStr(ctx, global, "__cipherFree",
                               JS_NewCFunction(ctx, cipher_free_cfunc, "__cipherFree", 1));
    }
    if (rc >= 0) {
        rc = JS_SetPropertyStr(ctx, global, "__cipherDo",
                               JS_NewCFunction(ctx, cipher_do_cfunc, "__cipherDo", 3));
    }
    JS_FreeValue(ctx, global);
    return rc < 0 ? -1 : 0;
}

/* ======================================================================== */
/* L3 host-callback probe (B): JS -> QuickJS C function -> napi_call_function
 * -> ArkTS, on the same thread. Additive and compiled out with
 * -DBRIDGE_HOST_PROBE=0. Nothing below is used by the production paths. */
/* ======================================================================== */

#ifndef BRIDGE_HOST_PROBE
#define BRIDGE_HOST_PROBE 1
#endif

#if BRIDGE_HOST_PROBE

typedef struct HostProbe {
    napi_env env;          /* env of the NAPI call that armed the probe */
    napi_ref fn_ref;       /* the ArkTS function to call from JS */
    int tid;               /* thread that armed it */
    int cb_count;          /* how many times JS called the C function */
    int getref_status;     /* napi_status of napi_get_reference_value */
    int arg_status;        /* napi_status of napi_create_string_utf8 */
    int call_status;       /* napi_status of napi_call_function */
    char cb_arg[256];      /* argument JS passed in, truncated copy for logging */
    char cb_result[512];   /* what ArkTS returned, truncated copy for logging */
    char *cb_arg_full;     /* owned: full argument actually forwarded to ArkTS */
    char *cb_result_full;  /* owned: full return value actually handed back to JS */
    size_t cb_arg_len;
    size_t cb_result_len;
    char error[160];
} HostProbe;

/* Thread-local: the C function runs on the same thread as the eval that armed us. */
static __thread HostProbe *t_probe = NULL;
/* Which env/thread ran napi module Init (one per ArkTS runtime: main, each worker). */
static __thread napi_env t_init_env = NULL;
static __thread int t_init_tid = 0;
static napi_env g_last_init_env = NULL;
static int g_last_init_tid = 0;

/* Cross-thread probe state: armed on thread A, invoked from thread B. */
static napi_env g_cross_env = NULL;
static napi_ref g_cross_ref = NULL;
static int g_cross_tid = 0;

static int probe_tid(void) {
    return (int)syscall(SYS_gettid);
}

static void probe_set_error(HostProbe *p, const char *fmt, int a) {
    snprintf(p->error, sizeof(p->error), fmt, a);
}

/* The QuickJS C function JS sees as __arktsCall(x). It re-enters ArkTS through
 * napi_call_function using the env captured when the probe was armed. */
static JSValue host_probe_js_call(JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
    (void)this_val;
    HostProbe *p = t_probe;
    if (p == NULL || p->fn_ref == NULL || p->env == NULL) {
        return JS_NewString(ctx, "ERR:probe-not-armed");
    }
    p->cb_count++;

    JSValue argv0 = (argc > 0) ? argv[0] : JS_UNDEFINED;
    char *arg = js_to_cstr(ctx, argv0, "");
    if (p->cb_arg_full != NULL) free(p->cb_arg_full);
    p->cb_arg_full = arg;   /* full, owned until the NAPI call returns */
    p->cb_arg_len = arg != NULL ? strlen(arg) : 0;
    snprintf(p->cb_arg, sizeof(p->cb_arg), "%s", arg != NULL ? arg : "");

    napi_value fn = NULL;
    napi_status s = napi_get_reference_value(p->env, p->fn_ref, &fn);
    p->getref_status = (int)s;
    if (s != napi_ok) {
        probe_set_error(p, "napi_get_reference_value status=%d", (int)s);
        snprintf(p->cb_result, sizeof(p->cb_result), "%s", p->error);
        return JS_NewString(ctx, p->error);
    }

    napi_value argn = NULL;
    s = napi_create_string_utf8(p->env, p->cb_arg_full != NULL ? p->cb_arg_full : "",
                                NAPI_AUTO_LENGTH, &argn);
    p->arg_status = (int)s;
    if (s != napi_ok) {
        probe_set_error(p, "napi_create_string_utf8 status=%d", (int)s);
        snprintf(p->cb_result, sizeof(p->cb_result), "%s", p->error);
        return JS_NewString(ctx, p->error);
    }

    napi_value recv = NULL;
    napi_get_undefined(p->env, &recv);
    napi_value args[1];
    args[0] = argn;
    napi_value ret = NULL;
    s = napi_call_function(p->env, recv, fn, 1, args, &ret);
    p->call_status = (int)s;
    if (s != napi_ok) {
        bool pending = false;
        napi_is_exception_pending(p->env, &pending);
        probe_set_error(p, "napi_call_function status=%d", (int)s);
        snprintf(p->cb_result, sizeof(p->cb_result), "%s pendingException=%d", p->error, (int)pending);
        if (pending) {
            napi_value exc = NULL;
            if (napi_get_and_clear_last_exception(p->env, &exc) == napi_ok && exc != NULL) {
                char *es = napi_take_string(p->env, exc);
                if (es != NULL) {
                    size_t used = strlen(p->cb_result);
                    snprintf(p->cb_result + used, sizeof(p->cb_result) - used, " exc=%s", es);
                    free(es);
                }
            }
        }
        return JS_NewString(ctx, p->cb_result);
    }

    char *rs = napi_take_string(p->env, ret);
    if (p->cb_result_full != NULL) free(p->cb_result_full);
    p->cb_result_full = rs;  /* full, owned until the NAPI call returns */
    p->cb_result_len = rs != NULL ? strlen(rs) : 0;
    snprintf(p->cb_result, sizeof(p->cb_result), "%s", rs != NULL ? rs : "");
    return JS_NewString(ctx, rs != NULL ? rs : "");
}

/* Install __arktsCall into the engine's global object (overwrites previous). */
static int probe_install_cfunc(JsEngine *e) {
    JSContext *ctx = e->ctx;
    JSValue fn = JS_NewCFunction(ctx, host_probe_js_call, "__arktsCall", 1);
    if (JS_IsException(fn)) {
        JS_FreeValue(ctx, JS_GetException(ctx));
        return -1;
    }
    JSValue global = JS_GetGlobalObject(ctx);
    int rc = JS_SetPropertyStr(ctx, global, "__arktsCall", fn); /* takes ownership of fn */
    JS_FreeValue(ctx, global);
    return rc < 0 ? -1 : 0;
}

static void host_probe_free(HostProbe *p) {
    if (p == NULL) return;
    if (p->cb_arg_full != NULL) free(p->cb_arg_full);
    if (p->cb_result_full != NULL) free(p->cb_result_full);
    free(p);
}

static napi_value host_probe_result_to_napi(napi_env env, HostProbe *p, EvalOut *out, int handle) {
    napi_value o;
    napi_create_object(env, &o);
    set_int(env, o, "handle", handle);
    set_bool(env, o, "ok", out->ok);
    set_int(env, o, "tid", p->tid);
    set_int(env, o, "initTid", t_init_tid);
    set_int(env, o, "lastInitTid", g_last_init_tid);
    set_bool(env, o, "initEnvMatch", p->env == t_init_env);
    set_bool(env, o, "envIsLastInit", p->env == g_last_init_env);
    set_int(env, o, "cbCount", p->cb_count);
    set_int(env, o, "getrefStatus", p->getref_status);
    set_int(env, o, "argStatus", p->arg_status);
    set_int(env, o, "callStatus", p->call_status);
    set_str(env, o, "cbArg", p->cb_arg);
    set_int(env, o, "cbArgLen", (int64_t)p->cb_arg_len);
    set_str(env, o, "cbResult", p->cb_result);
    set_int(env, o, "cbResultLen", (int64_t)p->cb_result_len);
    set_str(env, o, "probeError", p->error);
    set_str(env, o, "value", out->value != NULL ? out->value : "");
    set_str(env, o, "valueKind", out->value_kind != NULL ? out->value_kind : "");
    set_bool(env, o, "interrupted", out->interrupted);
    set_double(env, o, "elapsedMs", out->elapsed_ms);
    set_int(env, o, "interruptCount", out->interrupt_count);
    set_str(env, o, "errorName", out->error_name != NULL ? out->error_name : "");
    set_str(env, o, "errorMessage", out->error_message != NULL ? out->error_message : "");
    set_str(env, o, "errorStack", out->error_stack != NULL ? out->error_stack : "");
    return o;
}

/* hostProbeEval(handle, fn, source, timeoutMs) -> object
 * Arms fn as the ArkTS callback, installs __arktsCall(x) into the JS global
 * object of the runtime, then evaluates source (which may call __arktsCall). */
static napi_value HostProbeEval(napi_env env, napi_callback_info info) {
    size_t argc = 4;
    napi_value argv[4] = {NULL, NULL, NULL, NULL};
    napi_get_cb_info(env, info, &argc, argv, NULL, NULL);
    int32_t handle = napi_take_int32(env, argv[0], 0);
    char *source = napi_take_string(env, argv[2]);
    double timeout_ms = napi_take_double(env, argv[3], 5000.0);
    napi_valuetype fn_type = napi_undefined;
    if (argv[1] != NULL) napi_typeof(env, argv[1], &fn_type);

    HostProbe *p = (HostProbe *)calloc(1, sizeof(HostProbe));
    EvalOut out;
    if (p == NULL) {
        napi_value o;
        napi_create_object(env, &o);
        set_bool(env, o, "ok", 0);
        set_str(env, o, "errorName", "ProbeError");
        set_str(env, o, "errorMessage", "out of memory");
        if (source != NULL) free(source);
        return o;
    }
    p->env = env;
    p->tid = probe_tid();
    p->getref_status = -1;
    p->arg_status = -1;
    p->call_status = -1;

    pthread_mutex_lock(&g_lock);
    JsEngine *e = engine_find(handle);
    pthread_mutex_unlock(&g_lock);

    if (e == NULL || e->ctx == NULL || fn_type != napi_function || source == NULL) {
        eval_out_init(&out);
        out.error_name = xstrdup("ProbeError");
        out.error_message = xstrdup(e == NULL || e->ctx == NULL ? "runtime not found" : (fn_type != napi_function ? "fn is not a function" : "invalid source"));
        out.error_stack = xstrdup("");
        napi_value o = host_probe_result_to_napi(env, p, &out, handle);
        eval_out_free(&out);
        host_probe_free(p);
        if (source != NULL) free(source);
        return o;
    }

    napi_status rs = napi_create_reference(env, argv[1], 1, &p->fn_ref);
    if (rs != napi_ok) {
        eval_out_init(&out);
        out.error_name = xstrdup("ProbeError");
        out.error_message = xstrdup("napi_create_reference failed");
        out.error_stack = xstrdup("");
        napi_value o = host_probe_result_to_napi(env, p, &out, handle);
        eval_out_free(&out);
        host_probe_free(p);
        free(source);
        return o;
    }

    if (probe_install_cfunc(e) < 0) {
        napi_delete_reference(env, p->fn_ref);
        p->fn_ref = NULL;
        eval_out_init(&out);
        out.error_name = xstrdup("ProbeError");
        out.error_message = xstrdup("JS_NewCFunction failed");
        out.error_stack = xstrdup("");
        napi_value o = host_probe_result_to_napi(env, p, &out, handle);
        eval_out_free(&out);
        host_probe_free(p);
        free(source);
        return o;
    }

    HostProbe *prev = t_probe;
    t_probe = p;
    engine_eval(e, source, NULL, timeout_ms, "<host-probe>", &out);
    t_probe = prev;

    napi_value o = host_probe_result_to_napi(env, p, &out, handle);
    eval_out_free(&out);
    if (p->fn_ref != NULL) napi_delete_reference(env, p->fn_ref);
    host_probe_free(p);
    free(source);
    return o;
}

/* hostProbeInfo() -> object {tid, initTid, lastInitTid, initEnvMatch} */
static napi_value HostProbeInfo(napi_env env, napi_callback_info info) {
    (void)info;
    napi_value o;
    napi_create_object(env, &o);
    set_int(env, o, "tid", probe_tid());
    set_int(env, o, "initTid", t_init_tid);
    set_int(env, o, "lastInitTid", g_last_init_tid);
    set_bool(env, o, "initEnvMatch", env == t_init_env);
    set_bool(env, o, "envIsLastInit", env == g_last_init_env);
    set_bool(env, o, "hasModuleEnv", t_init_env != NULL);
    return o;
}

/* hostProbeCaptureEnv(fn) -> boolean
 * Saves (env, fn) for the cross-thread test. Must be called on the thread whose
 * env you want to misuse later. */
static napi_value HostProbeCaptureEnv(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value argv[1] = {NULL};
    napi_get_cb_info(env, info, &argc, argv, NULL, NULL);
    napi_valuetype t = napi_undefined;
    if (argv[0] != NULL) napi_typeof(env, argv[0], &t);
    napi_value result;
    if (t != napi_function) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    if (g_cross_ref != NULL && g_cross_env != NULL) {
        napi_delete_reference(g_cross_env, g_cross_ref);
    }
    g_cross_env = env;
    g_cross_ref = NULL;
    g_cross_tid = probe_tid();
    napi_create_reference(env, argv[0], 1, &g_cross_ref);
    napi_get_boolean(env, true, &result);
    return result;
}

/* hostProbeCrossEnv(handle, source) -> object
 * Calls the ArkTS function captured by hostProbeCaptureEnv using its own env,
 * from whatever thread this runs on. Expected to fail or abort: the point is
 * to record the concrete behaviour. */
static napi_value HostProbeCrossEnv(napi_env env, napi_callback_info info) {
    size_t argc = 2;
    napi_value argv[2] = {NULL, NULL};
    napi_get_cb_info(env, info, &argc, argv, NULL, NULL);
    int32_t handle = napi_take_int32(env, argv[0], 0);
    char *source = napi_take_string(env, argv[1]);

    napi_value o;
    napi_create_object(env, &o);
    set_int(env, o, "currentTid", probe_tid());
    set_int(env, o, "capturedTid", g_cross_tid);
    set_bool(env, o, "envIsCurrent", env == g_cross_env);
    set_bool(env, o, "armed", g_cross_ref != NULL && g_cross_env != NULL);

    pthread_mutex_lock(&g_lock);
    JsEngine *e = engine_find(handle);
    pthread_mutex_unlock(&g_lock);
    if (e == NULL || e->ctx == NULL || g_cross_ref == NULL || g_cross_env == NULL) {
        set_bool(env, o, "ok", 0);
        set_str(env, o, "errorMessage", "precondition failed");
        if (source != NULL) free(source);
        return o;
    }

    /* Install a C function that uses the *captured* env instead of the current one. */
    HostProbe *p = (HostProbe *)calloc(1, sizeof(HostProbe));
    if (p == NULL) {
        set_bool(env, o, "ok", 0);
        set_str(env, o, "errorMessage", "out of memory");
        free(source);
        return o;
    }
    p->env = g_cross_env;   /* deliberate: foreign env */
    p->fn_ref = g_cross_ref;
    p->tid = probe_tid();

    EvalOut out;
    eval_out_init(&out);
    if (probe_install_cfunc(e) < 0) {
        out.error_name = xstrdup("ProbeError");
        out.error_message = xstrdup("JS_NewCFunction failed");
        out.error_stack = xstrdup("");
    } else {
        HostProbe *prev = t_probe;
        t_probe = p;
        engine_eval(e, source != NULL ? source : "__arktsCall('cross')", NULL, 3000.0, "<host-probe-cross>", &out);
        t_probe = prev;
    }

    set_bool(env, o, "ok", out.ok);
    set_int(env, o, "cbCount", p->cb_count);
    set_int(env, o, "getrefStatus", p->getref_status);
    set_str(env, o, "cbResult", p->cb_result);
    set_str(env, o, "probeError", p->error);
    set_str(env, o, "value", out.value != NULL ? out.value : "");
    set_str(env, o, "errorName", out.error_name != NULL ? out.error_name : "");
    set_str(env, o, "errorMessage", out.error_message != NULL ? out.error_message : "");
    eval_out_free(&out);
    host_probe_free(p);
    if (source != NULL) free(source);
    return o;
}

#endif /* BRIDGE_HOST_PROBE */

static napi_value Init(napi_env env, napi_value exports) {
#if BRIDGE_HOST_PROBE
    /* Remember which ArkTS runtime (thread) this module instance belongs to. The
     * main thread and every worker each get their own Init/env. */
    t_init_env = env;
    t_init_tid = (int)syscall(SYS_gettid);
    g_last_init_env = env;
    g_last_init_tid = t_init_tid;
#endif
    napi_property_descriptor desc[] = {
        {"buildInfo", NULL, BuildInfo, NULL, NULL, NULL, napi_default, NULL},
        {"currentTid", NULL, CurrentTid, NULL, NULL, NULL, napi_default, NULL},
        {"createRuntime", NULL, CreateRuntime, NULL, NULL, NULL, napi_default, NULL},
        {"destroyRuntime", NULL, DestroyRuntime, NULL, NULL, NULL, napi_default, NULL},
        {"resetRuntime", NULL, ResetRuntime, NULL, NULL, NULL, napi_default, NULL},
        {"evalInRuntime", NULL, EvalInRuntime, NULL, NULL, NULL, napi_default, NULL},
        {"evaluate", NULL, Evaluate, NULL, NULL, NULL, napi_default, NULL},
        {"setHostObject", NULL, SetHostObject, NULL, NULL, NULL, napi_default, NULL},
        {"hostObjectNames", NULL, HostObjectNames, NULL, NULL, NULL, napi_default, NULL},
        {"runtimeStats", NULL, RuntimeStats, NULL, NULL, NULL, napi_default, NULL},
#if BRIDGE_HOST_PROBE
        {"hostProbeEval", NULL, HostProbeEval, NULL, NULL, NULL, napi_default, NULL},
        {"hostProbeInfo", NULL, HostProbeInfo, NULL, NULL, NULL, napi_default, NULL},
        {"hostProbeCaptureEnv", NULL, HostProbeCaptureEnv, NULL, NULL, NULL, napi_default, NULL},
        {"hostProbeCrossEnv", NULL, HostProbeCrossEnv, NULL, NULL, NULL, napi_default, NULL},
#endif
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}

static napi_module g_module = {1, 0, NULL, Init, "quickjsbridge", NULL, {0}};

__attribute__((constructor)) static void RegisterModule(void) {
    napi_module_register(&g_module);
}
