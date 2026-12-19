"""
Rendercanvas.canvas — RenderCanvas: GLFW window + wgpu Surface, glued together.

Usage (typical render loop):

    var instance = Instance()
    var adapter  = instance.request_adapter()
    var device   = adapter.request_device()
    var canvas   = RenderCanvas(adapter, device, 800, 600, "Hello wgpu")

    while canvas.is_open():
        canvas.poll()
        var (tex, status) = canvas.next_frame()
        if status == 1 or status == 2:
            # ... render to tex via device ...
            canvas.present()

    _ = canvas^   # explicit drop (calls glfwDestroyWindow + glfwTerminate)

The title String must not be empty (GLFW requirement).
"""

from std.memory import OpaquePointer
from wgpu._backend.wgpu_native.types import WGPUTextureHandle
from wgpu._backend.wgpu_native.nulls import null_opaque, null_ptr, null_any_ptr
from wgpu.adapter import Adapter
from wgpu.device import Device
from wgpu.surface import Surface, SurfaceFrame
from wgpu.rendercanvas.glfw import GLFWLib, GLFW_CLIENT_API, GLFW_NO_API, GLFW_RESIZABLE, GLFW_TRUE
from wgpu.rendercanvas.input import InputState


comptime NULL_PTR = null_opaque()


struct RenderCanvas(Movable):
    """Owns a GLFW window and a configured wgpu Surface.

    The caller retains ownership of their Adapter and Device —
    both must outlive the RenderCanvas.
    """

    var _glfw:    GLFWLib
    var _window:  OpaquePointer[MutUntrackedOrigin]
    var _surface: Surface
    var _width:   Int32
    var _height:  Int32
    var input:    InputState

    def __init__(
        out self,
        adapter: Adapter,
        device: Device,
        width:  Int32,
        height: Int32,
        title:  String,
    ) raises:
        # --- Init GLFW ---------------------------------------------------
        var glfw = GLFWLib()
        var ok = glfw.init()
        if not Bool(ok):
            raise Error("glfwInit() failed")

        glfw.window_hint(GLFW_CLIENT_API, GLFW_NO_API)  # no OpenGL context
        glfw.window_hint(GLFW_RESIZABLE, GLFW_TRUE)

        # Pass null-terminated title; String internal buffer is null-terminated.
        var title_bytes = title.as_bytes()
        var raw         = Pointer(title_bytes.unsafe_ptr()).unsafe_bitcast[NoneType]()
        var title_ptr   = rebind[OpaquePointer[MutUntrackedOrigin]](raw)
        var window = glfw.create_window(width, height, title_ptr)
        _ = title_bytes  # keep alive past glfwCreateWindow
        if window == NULL_PTR:
            glfw.terminate()
            raise Error("glfwCreateWindow() returned NULL")

        # --- Detect platform, create Surface, then configure --------------
        # Any failure in this block must tear down GLFW resources.
        var surface: Surface
        # try:
        # Try Wayland first (preferred on modern Linux); fall back to X11.
        var display = glfw.get_wayland_display()
        if display != NULL_PTR:
            var wl_surf = glfw.get_wayland_window(window)
            if wl_surf == NULL_PTR:
                pass
                # raise Error("glfwGetWaylandWindow() returned NULL")
            surface = adapter.create_surface_wayland(display, wl_surf)
        else:
            var x11_disp = glfw.get_x11_display()
            if x11_disp == NULL_PTR:
                pass
                # raise Error("No Wayland or X11 display available from GLFW")
            var x11_win = glfw.get_x11_window(window)
            surface = adapter.create_surface_xlib(x11_disp, x11_win)

        # Configure surface (pick format, set up swapchain).
        surface.configure(adapter.handle(), device.handle().raw, UInt32(width), UInt32(height))
        # except:
        #     glfw.destroy_window(window)
        #     glfw.terminate()
        #     raise

        # --- Install input callbacks (key, mouse, cursor, scroll) --------
        glfw.install_input_callbacks(window)

        # --- Store ---
        self._glfw    = glfw^
        self._window  = window
        self._surface = surface^
        self._width   = width
        self._height  = height
        self.input    = InputState()

    def __init__(out self, *, deinit move: Self):
        self._glfw    = move._glfw^
        self._window  = move._window
        self._surface = move._surface^
        self._width   = move._width
        self._height  = move._height
        self.input    = move.input^

    def __deinit__(deinit self):
        self._glfw.destroy_window(self._window)
        self._glfw.terminate()

    # ------------------------------------------------------------------
    # Render loop helpers
    # ------------------------------------------------------------------

    def is_open(self) -> Bool:
        """Returns True while the window close button has not been pressed."""
        return not Bool(self._glfw.window_should_close(self._window))

    def poll(mut self):
        """Process pending window / input events (call once per frame).

        Clears per-frame input state, pumps GLFW events, then drains the
        C-side event queue into self.input.
        """
        self.input.begin_frame()
        self._glfw.poll_events()
        self.input.update(self._glfw)

    def next_frame(self) -> SurfaceFrame:
        """Acquire the next swapchain texture.

        Returns a SurfaceFrame. Call is_renderable() to decide whether
        to draw — skip the frame body when it returns False.
        """
        return self._surface.get_current_texture()

    def present(self):
        """Present the rendered frame to the window."""
        self._surface.present()

    # ------------------------------------------------------------------
    # Properties
    # ------------------------------------------------------------------

    def surface_format(self) -> UInt32:
        return self._surface.format()

    def width(self) -> Int32:
        return self._width

    def height(self) -> Int32:
        return self._height
