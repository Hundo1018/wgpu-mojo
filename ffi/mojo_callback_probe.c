#include <stdint.h>

// Minimal ABI probe for Mojo def callback interoperability.
typedef int64_t (*mojo_probe_cb_t)(int64_t);

int64_t mojo_probe_invoke(mojo_probe_cb_t cb, int64_t value) {
    if (cb == 0) {
        return -1;
    }
    return cb(value);
}

// ---------------------------------------------------------------
// Phase 4 extended probes: struct-parameter callbacks
// ---------------------------------------------------------------

// WGPUStringView-equivalent (16 bytes: ptr + size_t)
typedef struct {
    const char* data;
    uint64_t    length;
} StringView16;

// Two-field result struct (16 bytes)
typedef struct {
    uint64_t handle;
    uint32_t status;
} AdapterResult;

// Probe 1: callback receives a 16-byte struct by value
// Mimics simplified wgpu adapter callback:
//   void(uint32_t status, void* adapter, StringView16 message, void* ud1, void* ud2)
typedef void (*mojo_adapter_like_cb)(uint32_t status, void* adapter,
                                      StringView16 message,
                                      void* ud1, void* ud2);

void mojo_probe_adapter_callback(mojo_adapter_like_cb cb) {
    if (cb == 0) return;
    StringView16 msg = { "hello", 5 };
    AdapterResult result = { 0, 0 };
    // Call the Mojo callback exactly like wgpu would
    cb(42,                          // status
       (void*)(uintptr_t)0xBEEF,   // adapter handle
       msg,                         // 16-byte struct by value
       (void*)&result,              // userdata1
       (void*)0);                   // userdata2
    // After callback, result should be filled
}

// Probe 2: callback receives only scalar args (decomposed StringView)
typedef void (*mojo_scalar_cb)(uint32_t status, void* adapter,
                                const char* msg_data, uint64_t msg_len,
                                void* ud1, void* ud2);

void mojo_probe_scalar_callback(mojo_scalar_cb cb) {
    if (cb == 0) return;
    AdapterResult result = { 0, 0 };
    cb(42, (void*)(uintptr_t)0xBEEF, "hello", 5, (void*)&result, (void*)0);
}

// Probe 3: return the result from C side for Mojo to verify
// This calls the callback and returns the result struct
uint64_t mojo_probe_adapter_result_handle(mojo_adapter_like_cb cb) {
    AdapterResult result = { 0, 0 };
    StringView16 msg = { "hello", 5 };
    cb(42, (void*)(uintptr_t)0xBEEF, msg, (void*)&result, (void*)0);
    return result.handle;
}

uint32_t mojo_probe_adapter_result_status(mojo_adapter_like_cb cb) {
    AdapterResult result = { 0, 0 };
    StringView16 msg = { "hello", 5 };
    cb(42, (void*)(uintptr_t)0xBEEF, msg, (void*)&result, (void*)0);
    return result.status;
}

uint64_t mojo_probe_scalar_result_handle(mojo_scalar_cb cb) {
    AdapterResult result = { 0, 0 };
    cb(42, (void*)(uintptr_t)0xBEEF, "hello", 5, (void*)&result, (void*)0);
    return result.handle;
}

uint32_t mojo_probe_scalar_result_status(mojo_scalar_cb cb) {
    AdapterResult result = { 0, 0 };
    cb(42, (void*)(uintptr_t)0xBEEF, "hello", 5, (void*)&result, (void*)0);
    return result.status;
}

// Probe 4: accept a raw function pointer (void*) and invoke it as a callback
// This tests if we can pass a Mojo def as an OpaquePtr and C can invoke it
uint64_t mojo_probe_invoke_raw_fnptr(void* fnptr) {
    if (fnptr == 0) return 0xDEAD;
    mojo_adapter_like_cb cb = (mojo_adapter_like_cb)fnptr;
    AdapterResult result = { 0, 0 };
    StringView16 msg = { "test", 4 };
    cb(99, (void*)(uintptr_t)0xCAFE, msg, (void*)&result, (void*)0);
    return result.handle;
}

// Probe 5: >16-byte struct by value (40-byte callback-info-like payload)
typedef struct {
    void*    next_in_chain;
    uint32_t mode;
    // 4-byte ABI padding here on x86_64 SysV before next pointer field
    void*    callback;
    void*    userdata1;
    void*    userdata2;
} CallbackInfo40;

uint64_t mojo_probe_cbinfo40_checksum(CallbackInfo40 info) {
    uint64_t out = 0;
    out ^= (uint64_t)(uintptr_t)info.next_in_chain;
    out ^= ((uint64_t)info.mode) << 32;
    out ^= (uint64_t)(uintptr_t)info.callback;
    out ^= (uint64_t)(uintptr_t)info.userdata1;
    out ^= (uint64_t)(uintptr_t)info.userdata2;
    return out;
}

// ---------------------------------------------------------------
// The shape wgpu-native uses since the callbacks moved to Mojo:
// a 40-byte *CallbackInfo passed BY VALUE whose `callback` field is a
// Mojo abi("C") function, called back with a 16-byte WGPUStringView by
// value. Mirrors wgpuInstanceRequestAdapter / wgpuDevicePopErrorScope, so
// tests/test_callback_abi.mojo pins the exact ABI on every CI platform
// without needing a GPU.
// ---------------------------------------------------------------

void mojo_probe_dispatch_adapter_like(CallbackInfo40 info) {
    StringView16 msg = { "hello", 5 };
    ((mojo_adapter_like_cb)info.callback)(
        42, (void*)(uintptr_t)0xBEEF, msg, info.userdata1, info.userdata2);
}

typedef void (*mojo_pop_error_like_cb)(uint32_t status, uint32_t type,
                                        StringView16 message,
                                        void* ud1, void* ud2);

// Calls back with a message whose storage is clobbered as soon as the
// callback returns, as wgpu-native's is freed: the callee must copy it.
void mojo_probe_dispatch_pop_error_like(CallbackInfo40 info) {
    char text[] = "validation: héllo";
    StringView16 msg = { text, sizeof(text) - 1 };
    ((mojo_pop_error_like_cb)info.callback)(1, 2, msg, info.userdata1, info.userdata2);
    volatile char* t = text;   /* volatile: the clobber must not be elided */
    for (unsigned i = 0; i < sizeof(text); i++) t[i] = 'X';
}

// NULL in every place webgpu.h allows it: no adapter, a NULL string view.
void mojo_probe_dispatch_adapter_null(CallbackInfo40 info) {
    StringView16 msg = { 0, 0 };
    ((mojo_adapter_like_cb)info.callback)(3, 0, msg, info.userdata1, info.userdata2);
}

// A NULL view whose length says "NUL-terminated" (SIZE_MAX): the callee must not read it.
void mojo_probe_dispatch_pop_error_null(CallbackInfo40 info) {
    StringView16 msg = { 0, (uint64_t)-1 };
    ((mojo_pop_error_like_cb)info.callback)(1, 1, msg, info.userdata1, info.userdata2);
}

// Same shape as wgpuDevicePoll: every argument has to arrive, in order, and
// NULL as NULL. Returns a different value for each argument that does not.
uint32_t mojo_probe_poll_like(void* device, uint32_t wait, const uint64_t* submission_index) {
    if (device != (void*)0x1234) return 1;
    if (wait != 1) return 2;
    if (submission_index != 0) return 3;
    return 0;
}
