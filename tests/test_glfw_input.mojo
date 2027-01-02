"""
GLFW input bindings: the polling calls, and events from GLFW's callbacks to `next_input_event()`.

Requires a display server (Wayland or X11; Xvfb will do) and libglfw.so.
"""

from std.memory import OpaquePointer
from std.testing import assert_equal, assert_false, assert_true
from wgpu._backend.wgpu_native.alloc_guard import raw_alloc
from wgpu.rendercanvas.glfw import (
    GLFWLib, INPUT_QUEUE_LEN, InputEventType,
    _on_cursor_pos, _on_key, _on_mouse_button, _on_scroll,
    GLFW_CLIENT_API, GLFW_NO_API, GLFW_RESIZABLE, GLFW_FALSE, GLFW_TRUE,
    GLFW_PRESS, GLFW_RELEASE, GLFW_MOD_SHIFT,
    GLFW_KEY_A,
    GLFW_MOUSE_BUTTON_LEFT, GLFW_MOUSE_BUTTON_RIGHT,
    GLFW_CURSOR,
)


def main() raises:
    """One GLFW lifecycle for every check: on Wayland glfwInit()/glfwTerminate()
    can be called only once per process (GTK types cannot be re-registered)."""
    var glfw = GLFWLib()
    assert_equal(glfw.init(), GLFW_TRUE)
    glfw.window_hint(GLFW_CLIENT_API, GLFW_NO_API)
    glfw.window_hint(GLFW_RESIZABLE, GLFW_FALSE)
    var title = String("test_input\0")
    var title_ptr = rebind[OpaquePointer[MutUnsafeUntrackedOrigin]](title.unsafe_ptr().unsafe_bitcast[NoneType]())
    var window = glfw.create_window(64, 64, title_ptr)
    _ = title
    assert_true(Bool(window))

    assert_equal(glfw.get_key(window, GLFW_KEY_A), GLFW_RELEASE)
    assert_equal(glfw.get_mouse_button(window, GLFW_MOUSE_BUTTON_LEFT), GLFW_RELEASE)
    var x = raw_alloc[Float64](1)
    var y = raw_alloc[Float64](1)
    glfw.get_cursor_pos(window, x, y)  # undefined for a new window: must only not crash
    x.unsafe_free()
    y.unsafe_free()
    assert_true(glfw.get_input_mode(window, GLFW_CURSOR) > 0)
    print("  PASS: polling calls")

    glfw.install_input_callbacks(window)
    glfw.poll_events()
    while glfw.next_input_event():
        pass  # some compositors report a cursor position when the window appears
    assert_equal(glfw.input_queue_count(), 0)

    # As GLFW calls them, so the events go through the window's user pointer.
    _on_key(window, GLFW_KEY_A, 38, GLFW_PRESS, GLFW_MOD_SHIFT)
    _on_mouse_button(window, GLFW_MOUSE_BUTTON_RIGHT, GLFW_RELEASE, 0)
    _on_cursor_pos(window, 12.5, 7.25)
    _on_scroll(window, 0.0, -1.5)
    assert_equal(glfw.input_queue_count(), 4)
    var key = glfw.next_input_event().value()
    assert_equal(key.type, InputEventType.KEY)
    assert_equal(key.key_or_button, GLFW_KEY_A)
    assert_equal(key.action, GLFW_PRESS)
    assert_equal(key.mods, GLFW_MOD_SHIFT)
    var button = glfw.next_input_event().value()
    assert_equal(button.type, InputEventType.MOUSE_BUTTON)
    assert_equal(button.key_or_button, GLFW_MOUSE_BUTTON_RIGHT)
    assert_equal(button.action, GLFW_RELEASE)
    var cursor = glfw.next_input_event().value()
    assert_equal(cursor.type, InputEventType.CURSOR_POS)
    assert_equal(cursor.x, 12.5)
    assert_equal(cursor.y, 7.25)
    var scroll = glfw.next_input_event().value()
    assert_equal(scroll.type, InputEventType.SCROLL)
    assert_equal(scroll.x, 0.0)
    assert_equal(scroll.y, -1.5)
    assert_false(glfw.next_input_event())
    print("  PASS: every event kind arrives in order with its fields")

    # A full queue pushes the oldest event out.
    for i in range(INPUT_QUEUE_LEN + 5):
        _on_cursor_pos(window, Float64(i), 0.0)
    assert_equal(glfw.input_queue_count(), INPUT_QUEUE_LEN)
    assert_equal(glfw.next_input_event().value().x, 5.0)
    while glfw.next_input_event():
        pass
    print("  PASS: a full queue keeps the newest events")

    # The handle can move after the callbacks are installed.
    var moved = glfw^
    _on_scroll(window, 3.0, 0.0)
    assert_equal(moved.next_input_event().value().x, 3.0)
    print("  PASS: the queue stays put when the handle moves")

    moved.remove_input_callbacks(window)
    moved.destroy_window(window)
    moved.terminate()
    print("All test_glfw_input tests passed")
