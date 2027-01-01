"""
Wgpu-native log routed into Mojo (`wgpu.diagnostics.LogCapture`).

Requires GPU hardware (adapter enumeration is what produces log traffic),
except the queue tests, which call the callback the way wgpu-native does.
"""

from std.ffi import external_call
from std.testing import assert_true, assert_equal
from wgpu.instance import Instance
from wgpu.diagnostics import LogCapture
from wgpu._backend.wgpu_native.alloc_guard import untracked
from wgpu._backend.wgpu_native.callbacks import LOG_QUEUE_LEN, LogQueue, _on_log, c_fn_ptr
from wgpu._backend.wgpu_native.cptr import COpaquePtr
from wgpu._backend.wgpu_native.native_ext import WGPULogLevel
from wgpu._backend.wgpu_native.structs import WGPUStringView, str_to_sv
from wgpu._backend.wgpu_native.types import WGPU_STRLEN


def test_queue_keeps_the_newest_messages() raises:
    """A full queue pushes the oldest message out and counts it."""
    var queue = LogQueue()
    for i in range(LOG_QUEUE_LEN + 3):
        var text = String(i)
        _on_log(WGPULogLevel.Info, str_to_sv(text), untracked(queue).unsafe_bitcast[NoneType]())
        _ = text
    assert_equal(queue.dropped(), 3)
    var held = queue.take_all()
    assert_equal(len(held), LOG_QUEUE_LEN)
    assert_equal(held[0].text, "3")
    assert_equal(held[LOG_QUEUE_LEN - 1].text, String(LOG_QUEUE_LEN + 2))
    assert_equal(len(queue.take_all()), 0)


def test_callback_reads_every_kind_of_view() raises:
    """A counted view, a NUL-terminated one, a NULL one, and text longer than
    the 511 bytes the queue once cut at."""
    var queue = LogQueue()
    var userdata = untracked(queue).unsafe_bitcast[NoneType]()
    var long = "é" * 2000
    _on_log(WGPULogLevel.Warn, str_to_sv(long), userdata)
    var terminated = String("ends at NUL\0not read")
    _on_log(WGPULogLevel.Error, WGPUStringView(str_to_sv(terminated).data, WGPU_STRLEN), userdata)
    _on_log(WGPULogLevel.Debug, WGPUStringView(None, WGPU_STRLEN), userdata)
    _ = long
    _ = terminated
    var held = queue.take_all()
    assert_equal(held[0].text, "é" * 2000)
    assert_equal(held[1].text, "ends at NUL")
    assert_equal(held[1].level, WGPULogLevel.Error)
    assert_equal(held[2].text, "")


def _log_500(userdata: COpaquePtr) abi("C") -> COpaquePtr:
    for i in range(500):
        var text = String(i)
        _on_log(WGPULogLevel.Info, str_to_sv(text), userdata)
        _ = text
    return None


def test_threads_lose_nothing() raises:
    """Messages logged by several threads at once are all held or counted."""
    var queue = LogQueue()
    var userdata = untracked(queue).unsafe_bitcast[NoneType]()
    var threads = Array[UInt64, 8](fill=0)
    for i in range(8):
        var status = external_call["pthread_create", Int32](
            Pointer(to=threads[i]), COpaquePtr(None), c_fn_ptr(_log_500), userdata
        )
        assert_equal(status, 0)
    for i in range(8):
        _ = external_call["pthread_join", Int32](threads[i], COpaquePtr(None))
    var held = queue.take_all()
    assert_equal(len(held), LOG_QUEUE_LEN)
    assert_equal(len(held) + Int(queue.dropped()), 8 * 500)
    for m in held:
        assert_true(0 <= Int(m.text) < 500, "a message was overwritten: " + m.text)


def test_log_captures_messages() raises:
    """At Trace level, bringing up an adapter must produce log traffic."""
    var instance = Instance()
    var log = LogCapture(WGPULogLevel.Trace)
    _ = instance.request_adapter()
    var msgs = log.drain()
    assert_true(len(msgs) > 0, "no log messages captured at Trace level")
    # Every line is "LEVEL: text" — the level prefix must be a known name.
    for m in msgs:
        var known = (
            m.startswith("ERROR: ") or m.startswith("WARN: ")
            or m.startswith("INFO: ") or m.startswith("DEBUG: ")
            or m.startswith("TRACE: ")
        )
        assert_true(known, "unexpected log level prefix: " + m)
    _ = instance^


def test_drain_is_destructive() raises:
    """Draining removes messages, so a second drain returns nothing new."""
    var instance = Instance()
    var log = LogCapture(WGPULogLevel.Trace)
    _ = instance.request_adapter()
    var first = log.drain()
    assert_true(len(first) > 0, "expected messages on the first drain")
    var second = log.drain()
    assert_equal(len(second), 0, "second drain should be empty, got " + String(len(second)))
    _ = instance^


def test_log_off_produces_nothing() raises:
    """At Off, the callback must receive nothing."""
    var instance = Instance()
    var log = LogCapture(WGPULogLevel.Trace)
    _ = instance.request_adapter()
    _ = log.drain()                       # clear whatever the bring-up logged
    log.set_level(WGPULogLevel.Off)
    _ = instance.request_adapter()
    assert_equal(len(log.drain()), 0, "messages arrived while logging was Off")
    _ = instance^


def test_a_destroyed_capture_is_no_longer_written() raises:
    """Wgpu-native goes on logging after the capture is gone."""
    var instance = Instance()
    var first = LogCapture(WGPULogLevel.Trace)
    _ = first^
    _ = instance.request_adapter()
    var second = LogCapture(WGPULogLevel.Trace)
    assert_equal(len(second.drain()), 0)
    _ = instance^


def main() raises:
    test_queue_keeps_the_newest_messages()
    print("  PASS: test_queue_keeps_the_newest_messages")
    test_callback_reads_every_kind_of_view()
    print("  PASS: test_callback_reads_every_kind_of_view")
    test_threads_lose_nothing()
    print("  PASS: test_threads_lose_nothing")
    test_log_captures_messages()
    print("  PASS: test_log_captures_messages")
    test_drain_is_destructive()
    print("  PASS: test_drain_is_destructive")
    test_log_off_produces_nothing()
    print("  PASS: test_log_off_produces_nothing")
    test_a_destroyed_capture_is_no_longer_written()
    print("  PASS: test_a_destroyed_capture_is_no_longer_written")
    print("test_log_capture: ALL PASSED")
