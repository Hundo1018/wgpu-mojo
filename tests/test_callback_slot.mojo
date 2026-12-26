"""CallbackSlot (#40): the cell a request's callback writes into is freed once, by whichever of its holder and the
callback lets go last. No GPU: the callbacks are called here the way wgpu-native calls them."""

from std.testing import assert_equal, assert_true, assert_false
from wgpu._backend.wgpu_native.callbacks import (
    CallbackResult, CallbackSlot, deliver, _MapResult, _PopErrorResult, _on_buffer_map, _on_pop_error_scope,
)
from wgpu._backend.wgpu_native.structs import WGPUStringView, str_to_sv


@fieldwise_init
struct Counted(CallbackResult):
    """A result that counts how often its cell is freed."""
    var frees: Optional[Pointer[Int, MutUnsafeUntrackedOrigin]]
    var status: UInt32

    @staticmethod
    def pending() -> Self:
        return Self(None, 0)

    def done(self) -> Bool:
        return self.status != 0

    def discard(self):
        if case .some(p) = self.frees:
            p[] += 1


def pointer_to(mut n: Int) -> Pointer[Int, MutUnsafeUntrackedOrigin]:
    return Pointer(to=n).unsafe_origin_cast[MutUnsafeUntrackedOrigin]()


def test_callback_first() raises:
    var frees = 0
    var slot = CallbackSlot[Counted]()
    assert_false(slot.done())
    deliver(slot.userdata1(), slot.userdata2(), Counted(pointer_to(frees), 1))
    assert_true(slot.done())
    assert_equal(frees, 0)  # the holder still reads it
    assert_equal(slot.result().status, UInt32(1))
    _ = slot^
    assert_equal(frees, 1)


def test_dropped_before_callback() raises:
    """What freeing the cell on a raise would get wrong: the callback still comes, and writes."""
    var frees = 0
    var slot = CallbackSlot[Counted]()
    var u1 = slot.userdata1()
    var u2 = slot.userdata2()
    _ = slot^
    deliver(u1, u2, Counted(pointer_to(frees), 1))
    assert_equal(frees, 1)


def wait_that_raises(mut u1: Int, mut u2: Int) raises:
    var slot = CallbackSlot[_MapResult]()
    u1 = Int(slot.userdata1().value())
    u2 = Int(slot.userdata2().value())
    if not slot.done():
        raise Error("the callback did not fire")


def test_raise_then_late_callback() raises:
    # many at once: a cell freed too early would be handed out again and written over
    var u1 = List[Int]()
    var u2 = List[Int]()
    for _ in range(1000):
        var a = 0
        var b = 0
        try:
            wait_that_raises(a, b)
        except:
            pass
        assert_true(a not in u1, "a cell was freed while its callback was still to come")
        u1.append(a)
        u2.append(b)
    for i in range(1000):
        _on_buffer_map(
            1, WGPUStringView(None, 0),
            Pointer[NoneType, MutUnsafeUntrackedOrigin](unsafe_from_address=u1[i]),
            Pointer[NoneType, MutUnsafeUntrackedOrigin](unsafe_from_address=u2[i]),
        )


def test_error_message_belongs_to_the_slot() raises:
    var text = String("a validation error")
    var slot = CallbackSlot[_PopErrorResult]()
    _on_pop_error_scope(1, 2, str_to_sv(text), slot.userdata1(), slot.userdata2())
    var r = slot.result()
    assert_equal(Int(r.message_len), text.byte_length())
    var copied = r.message_data.value().unsafe_bitcast[UInt8]()
    for i in range(text.byte_length()):
        assert_equal(copied.unsafe_offset(i)[], text.as_bytes()[i])
    _ = slot^
    var dropped = CallbackSlot[_PopErrorResult]()
    var u1 = dropped.userdata1()
    var u2 = dropped.userdata2()
    _ = dropped^
    _on_pop_error_scope(1, 2, str_to_sv(text), u1, u2)  # frees the cell and the copy it just made


def main() raises:
    test_callback_first()
    test_dropped_before_callback()
    test_raise_then_late_callback()
    test_error_message_belongs_to_the_slot()
    print("test_callback_slot: ALL PASSED")
