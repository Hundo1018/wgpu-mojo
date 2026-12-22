"""
Rendercanvas.input — High-level input state tracking for GLFW-backed windows.

Drains the C-side event ring buffer each frame and maintains per-key /
per-button pressed / just-pressed / just-released state, cursor position
with delta, and scroll accumulator.

Usage (inside a render loop):

    var input = InputState()
    while canvas.is_open():
        input.begin_frame()
        glfw.poll_events()
        input.update(glfw)

        if input.is_key_just_pressed(GLFW_KEY_ESCAPE):
            break
        var (mx, my) = input.get_mouse_pos()
"""

from wgpu.rendercanvas.glfw import (
    GLFWLib, MojoInputEvent, InputEventType,
    GLFW_PRESS, GLFW_RELEASE,
)
from wgpu._backend.wgpu_native.alloc_guard import raw_alloc

comptime _MAX_KEYS: Int = 512
comptime _MAX_MOUSE_BUTTONS: Int = 8
comptime _MAX_AXIS_DEVICES: Int = 4
comptime _MAX_AXES: Int = 8


struct InputState(Movable):
    """Per-frame input state tracker.

    Call begin_frame() before poll_events(), then update() after.
    Query state with is_key_pressed(), get_mouse_pos(), etc.
    """

    # Key state arrays — indexed by GLFW key code (0..511)
    var _keys_pressed:       Pointer[Bool, MutUnsafeUntrackedOrigin]
    var _keys_just_pressed:  Pointer[Bool, MutUnsafeUntrackedOrigin]
    var _keys_just_released: Pointer[Bool, MutUnsafeUntrackedOrigin]

    # Mouse button state (0..7)
    var _mouse_pressed:       Pointer[Bool, MutUnsafeUntrackedOrigin]
    var _mouse_just_pressed:  Pointer[Bool, MutUnsafeUntrackedOrigin]
    var _mouse_just_released: Pointer[Bool, MutUnsafeUntrackedOrigin]

    # Cursor position and per-frame delta
    var mouse_x:  Float64
    var mouse_y:  Float64
    var mouse_dx: Float64
    var mouse_dy: Float64
    # False until the first cursor event: that one only places the cursor.
    var _has_cursor: Bool

    # Scroll accumulator (reset each frame)
    var scroll_x: Float64
    var scroll_y: Float64

    # Latest analog axis values, indexed device * _MAX_AXES + axis.
    var _axes: Pointer[Float64, MutUnsafeUntrackedOrigin]

    def __init__(out self):
        self._keys_pressed       = raw_alloc[Bool](_MAX_KEYS)
        self._keys_just_pressed  = raw_alloc[Bool](_MAX_KEYS)
        self._keys_just_released = raw_alloc[Bool](_MAX_KEYS)
        self._mouse_pressed       = raw_alloc[Bool](_MAX_MOUSE_BUTTONS)
        self._mouse_just_pressed  = raw_alloc[Bool](_MAX_MOUSE_BUTTONS)
        self._mouse_just_released = raw_alloc[Bool](_MAX_MOUSE_BUTTONS)

        # Zero-initialize all arrays
        for i in range(_MAX_KEYS):
            self._keys_pressed.unsafe_offset(i)[]       = False
            self._keys_just_pressed.unsafe_offset(i)[]  = False
            self._keys_just_released.unsafe_offset(i)[] = False
        for i in range(_MAX_MOUSE_BUTTONS):
            self._mouse_pressed.unsafe_offset(i)[]       = False
            self._mouse_just_pressed.unsafe_offset(i)[]  = False
            self._mouse_just_released.unsafe_offset(i)[] = False

        self.mouse_x  = 0.0
        self.mouse_y  = 0.0
        self.mouse_dx = 0.0
        self.mouse_dy = 0.0
        self._has_cursor = False
        self.scroll_x = 0.0
        self.scroll_y = 0.0
        self._axes = raw_alloc[Float64](_MAX_AXIS_DEVICES * _MAX_AXES)
        for i in range(_MAX_AXIS_DEVICES * _MAX_AXES):
            self._axes.unsafe_offset(i)[] = 0.0

    def __init__(out self, *, deinit move: Self):
        self._keys_pressed       = move._keys_pressed
        self._keys_just_pressed  = move._keys_just_pressed
        self._keys_just_released = move._keys_just_released
        self._mouse_pressed       = move._mouse_pressed
        self._mouse_just_pressed  = move._mouse_just_pressed
        self._mouse_just_released = move._mouse_just_released
        self.mouse_x  = move.mouse_x
        self.mouse_y  = move.mouse_y
        self.mouse_dx = move.mouse_dx
        self.mouse_dy = move.mouse_dy
        self._has_cursor = move._has_cursor
        self.scroll_x = move.scroll_x
        self.scroll_y = move.scroll_y
        self._axes = move._axes

    def __deinit__(deinit self):
        self._keys_pressed.unsafe_free()
        self._keys_just_pressed.unsafe_free()
        self._keys_just_released.unsafe_free()
        self._mouse_pressed.unsafe_free()
        self._mouse_just_pressed.unsafe_free()
        self._mouse_just_released.unsafe_free()
        self._axes.unsafe_free()

    # ------------------------------------------------------------------
    # Frame lifecycle
    # ------------------------------------------------------------------

    def begin_frame(mut self):
        """Clear per-frame transient state. Call BEFORE poll_events()."""
        for i in range(_MAX_KEYS):
            self._keys_just_pressed.unsafe_offset(i)[]  = False
            self._keys_just_released.unsafe_offset(i)[] = False
        for i in range(_MAX_MOUSE_BUTTONS):
            self._mouse_just_pressed.unsafe_offset(i)[]  = False
            self._mouse_just_released.unsafe_offset(i)[] = False
        self.mouse_dx = 0.0
        self.mouse_dy = 0.0
        self.scroll_x = 0.0
        self.scroll_y = 0.0

    def update(mut self, glfw: GLFWLib):
        """Drain the C-side event queue and update state. Call AFTER poll_events()."""
        var evt = raw_alloc[MojoInputEvent](1)
        while Bool(glfw.poll_input_event(evt)):
            self._process_event(evt[])
        evt.unsafe_free()

    def release_all(mut self):
        """Release every held key and mouse button, as if each got a release event.
        Every analog axis is set to 0.

        Call when the window loses focus: a key let go while another window
        has focus never reports its release, so it would stay pressed.
        """
        for i in range(_MAX_KEYS):
            if self._keys_pressed.unsafe_offset(i)[]:
                self._keys_pressed.unsafe_offset(i)[]       = False
                self._keys_just_released.unsafe_offset(i)[] = True
        for i in range(_MAX_MOUSE_BUTTONS):
            if self._mouse_pressed.unsafe_offset(i)[]:
                self._mouse_pressed.unsafe_offset(i)[]       = False
                self._mouse_just_released.unsafe_offset(i)[] = True
        for i in range(_MAX_AXIS_DEVICES * _MAX_AXES):
            self._axes.unsafe_offset(i)[] = 0.0

    def process_event(mut self, event: MojoInputEvent):
        """Process a single input event (public, for testing without GLFW)."""
        self._process_event(event)

    # ------------------------------------------------------------------
    # Keyboard queries
    # ------------------------------------------------------------------

    def is_key_pressed(self, key: Int32) -> Bool:
        """True if the key is currently held down."""
        var idx = Int(key)
        if idx < 0 or idx >= _MAX_KEYS:
            return False
        return self._keys_pressed.unsafe_offset(idx)[]

    def is_key_just_pressed(self, key: Int32) -> Bool:
        """True if the key was pressed this frame."""
        var idx = Int(key)
        if idx < 0 or idx >= _MAX_KEYS:
            return False
        return self._keys_just_pressed.unsafe_offset(idx)[]

    def is_key_just_released(self, key: Int32) -> Bool:
        """True if the key was released this frame."""
        var idx = Int(key)
        if idx < 0 or idx >= _MAX_KEYS:
            return False
        return self._keys_just_released.unsafe_offset(idx)[]

    # ------------------------------------------------------------------
    # Mouse queries
    # ------------------------------------------------------------------

    def is_mouse_button_pressed(self, button: Int32) -> Bool:
        var idx = Int(button)
        if idx < 0 or idx >= _MAX_MOUSE_BUTTONS:
            return False
        return self._mouse_pressed.unsafe_offset(idx)[]

    def is_mouse_button_just_pressed(self, button: Int32) -> Bool:
        var idx = Int(button)
        if idx < 0 or idx >= _MAX_MOUSE_BUTTONS:
            return False
        return self._mouse_just_pressed.unsafe_offset(idx)[]

    def is_mouse_button_just_released(self, button: Int32) -> Bool:
        var idx = Int(button)
        if idx < 0 or idx >= _MAX_MOUSE_BUTTONS:
            return False
        return self._mouse_just_released.unsafe_offset(idx)[]

    # ------------------------------------------------------------------
    # Analog axis queries
    # ------------------------------------------------------------------

    def get_axis(self, device: Int32, axis: Int32) -> Float64:
        """Latest value of an axis, or 0.0 for an index out of range.

        Axis indices follow GLFW_GAMEPAD_AXIS_* / the W3C Gamepad API:
        0/1 left stick x/y, 2/3 right stick x/y, 4/5 triggers. y is
        positive downward. The value holds until the next AXIS event.
        """
        var d = Int(device)
        var a = Int(axis)
        if d < 0 or d >= _MAX_AXIS_DEVICES or a < 0 or a >= _MAX_AXES:
            return 0.0
        return self._axes.unsafe_offset(d * _MAX_AXES + a)[]

    # Mouse position/delta/scroll — access the public fields directly:
    #   input.mouse_x, input.mouse_y
    #   input.mouse_dx, input.mouse_dy
    #   input.scroll_x, input.scroll_y

    # ------------------------------------------------------------------
    # Internal
    # ------------------------------------------------------------------

    def _process_event(mut self, event: MojoInputEvent):
        # Cases must stay qualified (`InputEventType.X`): a bare name in a
        # `case` is a binding pattern that matches every value, so the inner
        # action checks stay `if`/`elif` on the module-level GLFW_* constants.
        match event.type:
            case InputEventType.KEY:
                var idx = Int(event.key_or_button)
                if idx >= 0 and idx < _MAX_KEYS:
                    if event.action == GLFW_PRESS:
                        self._keys_pressed.unsafe_offset(idx)[]      = True
                        self._keys_just_pressed.unsafe_offset(idx)[]  = True
                    elif event.action == GLFW_RELEASE:
                        self._keys_pressed.unsafe_offset(idx)[]       = False
                        self._keys_just_released.unsafe_offset(idx)[] = True
                    # GLFW_REPEAT: keys_pressed stays True, no just_pressed
            case InputEventType.MOUSE_BUTTON:
                var idx = Int(event.key_or_button)
                if idx >= 0 and idx < _MAX_MOUSE_BUTTONS:
                    if event.action == GLFW_PRESS:
                        self._mouse_pressed.unsafe_offset(idx)[]      = True
                        self._mouse_just_pressed.unsafe_offset(idx)[]  = True
                    elif event.action == GLFW_RELEASE:
                        self._mouse_pressed.unsafe_offset(idx)[]       = False
                        self._mouse_just_released.unsafe_offset(idx)[] = True
            case InputEventType.CURSOR_POS:
                var old_x = self.mouse_x
                var old_y = self.mouse_y
                self.mouse_x = event.x
                self.mouse_y = event.y
                # The first event has no previous position: without this guard it
                # would report a delta from (0, 0) to wherever the cursor is.
                if self._has_cursor:
                    self.mouse_dx += event.x - old_x
                    self.mouse_dy += event.y - old_y
                self._has_cursor = True
            case InputEventType.SCROLL:
                self.scroll_x += event.x
                self.scroll_y += event.y
            case InputEventType.AXIS:
                var d = Int(event.action)
                var a = Int(event.key_or_button)
                if d >= 0 and d < _MAX_AXIS_DEVICES and a >= 0 and a < _MAX_AXES:
                    self._axes.unsafe_offset(d * _MAX_AXES + a)[] = event.x
            case _:
                pass  # unknown event type from the C bridge: ignore
