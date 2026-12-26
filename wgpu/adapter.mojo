"""
Wgpu.adapter — Adapter wrapper for a selected WebGPU adapter.

Adapter owns an adapter handle and exposes adapter-specific operations:
device creation, adapter info queries, and surface creation.
"""

from wgpu._backend.wgpu_native.cptr import CPtr, COpaquePtr
from std.memory import ArcPointer
from wgpu._backend.wgpu_native.loader import WGPULib
from wgpu._backend.wgpu_native.alloc_guard import untracked
from wgpu._backend.wgpu_native.types import (
    WGPUAdapterHandle, WGPUDeviceHandle, WGPUInstanceHandle, WGPURequestDeviceStatus,
)
from wgpu._backend.wgpu_native.structs import (
    WGPUAdapterInfo, wgpu_limits_default, WGPUDeviceDescriptor, WGPUDeviceLostCallbackInfo,
    WGPUQueueDescriptor, WGPUStringView, WGPUUncapturedErrorCallbackInfo,
    WGPULimits, str_to_sv,
)
from wgpu.device import Device
from wgpu.instance_owner import InstanceOwner
from wgpu.pending import Pending
from wgpu._backend.wgpu_native.callbacks import _DeviceResult
from wgpu.surface import Surface, create_surface_wayland, create_surface_xlib


struct DeviceRequest(Movable):
    """A device request in flight; see `Adapter.request_device_async`."""

    var _owner: ArcPointer[InstanceOwner]
    var _req: Pending[_DeviceResult]

    def __init__(out self, owner: ArcPointer[InstanceOwner], var req: Pending[_DeviceResult]):
        self._owner = owner
        self._req = req^

    def __init__(out self, *, deinit move: Self):
        self._owner = move._owner^
        self._req = move._req^

    def ready(self) -> Bool:
        return self._req.ready()

    def wait(self) raises:
        self._req.wait()

    def take(self) raises -> Device:
        """The device. Raises if still pending or if the request failed."""
        var r = self._req.result()
        if r.status != WGPURequestDeviceStatus.Success:
            raise Error("wgpuAdapterRequestDevice failed, status=" + String(r.status))
        if not r.device:
            raise Error("wgpuAdapterRequestDevice returned null device")
        var lib = self._owner[].lib()
        var queue = lib[].device_get_queue(r.device)
        return Device(self._owner, lib, self._owner[].handle(), r.device, queue)


struct Adapter(Movable):
    """A selected WebGPU adapter.

    The caller must keep the originating Instance alive while this Adapter
    and its derived Device objects are in use.
    """

    var _owner: ArcPointer[InstanceOwner]
    var _lib: ArcPointer[WGPULib]
    var _inst: WGPUInstanceHandle
    var _handle: WGPUAdapterHandle
    var _info: WGPUAdapterInfo

    def __init__(
        out self,
        owner: ArcPointer[InstanceOwner],
        handle: WGPUAdapterHandle,
    ):
        self._owner = owner
        self._lib = owner[].lib()
        self._inst = owner[].handle()
        self._handle = handle
        var info = WGPUAdapterInfo(
            None,
            WGPUStringView.null_view(),
            WGPUStringView.null_view(),
            WGPUStringView.null_view(),
            WGPUStringView.null_view(),
            0, 0, 0, 0, 0, 0,
        )
        _ = self._lib[].adapter_get_info(self._handle, Pointer(to=info))
        self._info = info

    def __init__(out self, *, deinit move: Self):
        self._owner = move._owner^
        self._lib = move._lib^
        self._inst = move._inst
        self._handle = move._handle
        self._info = move._info

    def __deinit__(deinit self):
        self._lib[].adapter_release(self._handle)

    def adapter_info(self) -> WGPUAdapterInfo:
        return self._info

    def backend_type(self) -> UInt32:
        return self._info.backend_type

    def adapter_type(self) -> UInt32:
        return self._info.adapter_type

    def handle(self) -> WGPUAdapterHandle:
        return self._handle

    def request_device(
        self,
        label: String = "",
        required_features: List[UInt32] = [],
        required_limits: Optional[WGPULimits] = None,
    ) raises -> Device:
        """`required_limits`: start from `wgpu_limits_default()` (every field
        undefined = use the default) and raise only what you need."""
        var req = self.request_device_async(label, required_features, required_limits)
        req.wait()
        return req.take()

    def request_device_async(
        self,
        label: String = "",
        required_features: List[UInt32] = [],
        required_limits: Optional[WGPULimits] = None,
    ) -> DeviceRequest:
        """Request a device without blocking; see `request_device`."""
        var label_sv = str_to_sv(label) if label.byte_length() > 0 else WGPUStringView.null_view()

        var lost_cb = WGPUDeviceLostCallbackInfo(
            None,
            0,
            None,
            None,
            None,
        )
        var err_cb = WGPUUncapturedErrorCallbackInfo(
            None,
            None,
            None,
            None,
        )
        var queue_desc = WGPUQueueDescriptor(
            None,
            WGPUStringView.null_view(),
        )

        var limits = required_limits.or_else(wgpu_limits_default())
        var desc = WGPUDeviceDescriptor(
            None,
            label_sv,
            UInt(len(required_features)),
            untracked(required_features.unsafe_ptr()[]) if len(required_features) > 0 else CPtr[UInt32](None),
            untracked(limits) if required_limits else CPtr[WGPULimits](None),
            queue_desc,
            lost_cb,
            err_cb,
        )
        # The descriptor only has to outlive the call itself.
        var slot = self._lib[].adapter_request_device_start(self._handle, Pointer(to=desc))
        _ = limits
        return DeviceRequest(
            self._owner, Pending[_DeviceResult](self._lib, self._inst, None, slot^)
        )

    def create_surface_wayland(
        self,
        display: COpaquePtr,
        wayland_surface: COpaquePtr,
    ) raises -> Surface:
        return create_surface_wayland(self._lib, self._inst, display, wayland_surface)

    def create_surface_xlib(
        self,
        display: COpaquePtr,
        window: UInt64,
    ) raises -> Surface:
        return create_surface_xlib(self._lib, self._inst, display, window)
