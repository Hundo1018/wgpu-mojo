"""
ComputePassEncoder RAII wrapper.
"""

from std.memory import OpaquePointer
from std.memory import ArcPointer
from wgpu._backend.wgpu_native.loader import WGPULib
from wgpu._backend.wgpu_native.nulls import null_opaque, null_ptr, null_any_ptr
from wgpu._backend.wgpu_native.types import (
    WGPUComputePassEncoderHandle, WGPUComputePipelineHandle,
    WGPUBindGroupHandle, WGPUBufferHandle, WGPUQuerySetHandle,
)
from wgpu._backend.wgpu_native.structs import WGPUStringView, str_to_sv
from wgpu._backend.wgpu_native.handles import ComputePassEncoderHandle
from wgpu.pipeline import ComputePipeline
from wgpu.bind_group import BindGroup
from wgpu.buffer import Buffer
from wgpu.query_set import QuerySet


struct ComputePassEncoder(Movable, not Deinitable else "Must call end() or abandon()"):
    """RAII wrapper around a WGPUComputePassEncoder.

    Linear type: the compiler enforces that `end()` or `abandon()` is
    called before the encoder leaves scope.
    """

    var _lib:    ArcPointer[WGPULib]
    var _handle: WGPUComputePassEncoderHandle

    def __init__(out self, lib: ArcPointer[WGPULib], handle: WGPUComputePassEncoderHandle):
        self._lib    = lib
        self._handle = handle

    def __init__(out self, *, deinit move: Self):
        self._lib    = move._lib^
        self._handle = move._handle

    def set_pipeline(self, pipeline: WGPUComputePipelineHandle):
        self._lib[].compute_pass_set_pipeline(self._handle, pipeline)

    def set_pipeline(self, pipeline: ComputePipeline):
        """Wrapper-first overload — accepts RAII ComputePipeline directly."""
        self._lib[].compute_pass_set_pipeline(self._handle, pipeline.handle().raw)

    def set_bind_group(self, index: UInt32, bind_group: WGPUBindGroupHandle):
        self._lib[].compute_pass_set_bind_group(
            self._handle, index, bind_group, null_opaque(), UInt(0)
        )

    def set_bind_group(self, index: UInt32, bind_group: BindGroup):
        """Wrapper-first overload — accepts RAII BindGroup directly."""
        self._lib[].compute_pass_set_bind_group(
            self._handle, index, bind_group.handle().raw, null_opaque(), UInt(0)
        )

    def set_bind_group_with_offsets(
        self,
        index: UInt32,
        bind_group: WGPUBindGroupHandle,
        offsets: List[UInt32],
    ):
        var ptr = rebind[Pointer[UInt32, MutUntrackedOrigin]](offsets.unsafe_ptr())
        self._lib[].compute_pass_set_bind_group(
            self._handle, index, bind_group,
            ptr.unsafe_bitcast[NoneType](), UInt(len(offsets))
        )

    def set_bind_group_with_offsets(
        self,
        index: UInt32,
        bind_group: BindGroup,
        offsets: List[UInt32],
    ):
        """Wrapper-first overload — accepts RAII BindGroup directly."""
        var ptr = rebind[Pointer[UInt32, MutUntrackedOrigin]](offsets.unsafe_ptr())
        self._lib[].compute_pass_set_bind_group(
            self._handle, index, bind_group.handle().raw,
            ptr.unsafe_bitcast[NoneType](), UInt(len(offsets))
        )

    def dispatch_workgroups(self, x: UInt32, y: UInt32 = 1, z: UInt32 = 1):
        self._lib[].compute_pass_dispatch_workgroups(self._handle, x, y, z)

    def dispatch_workgroups_indirect(
        self, indirect_buffer: WGPUBufferHandle, indirect_offset: UInt64
    ):
        self._lib[].compute_pass_dispatch_workgroups_indirect(
            self._handle, indirect_buffer, indirect_offset
        )

    def dispatch_workgroups_indirect(
        self, indirect_buffer: Buffer, indirect_offset: UInt64
    ):
        """Wrapper-first overload — accepts RAII Buffer directly."""
        self._lib[].compute_pass_dispatch_workgroups_indirect(
            self._handle, indirect_buffer.handle().raw, indirect_offset
        )

    def end(deinit self):
        """End the compute pass and release the encoder (linear-type obligation)."""
        self._lib[].compute_pass_end(self._handle)
        self._lib[].compute_pass_release(self._handle)

    def abandon(deinit self):
        """Release without ending — for error-recovery paths."""
        self._lib[].compute_pass_release(self._handle)

    def handle(self) -> ComputePassEncoderHandle:
        return ComputePassEncoderHandle(self._handle)

    # ------------------------------------------------------------------
    # Debug groups
    # ------------------------------------------------------------------

    def push_debug_group(self, label: String):
        var sv = str_to_sv(label) if label.byte_length() > 0 else WGPUStringView.null_view()
        self._lib[].compute_pass_push_debug_group(self._handle, sv)

    def pop_debug_group(self):
        self._lib[].compute_pass_pop_debug_group(self._handle)

    def insert_debug_marker(self, label: String):
        var sv = str_to_sv(label) if label.byte_length() > 0 else WGPUStringView.null_view()
        self._lib[].compute_pass_insert_debug_marker(self._handle, sv)

    # ------------------------------------------------------------------
    # Label
    # ------------------------------------------------------------------

    # ------------------------------------------------------------------
    # wgpu-native extensions
    # ------------------------------------------------------------------

    def set_immediates(self, offset: UInt32, size_bytes: UInt32, data: OpaquePointer[MutUntrackedOrigin]):
        """Write immediate (push-constant) data. Requires the Immediates feature."""
        self._lib[].compute_pass_set_immediates(self._handle, offset, data, UInt(size_bytes))

    def begin_pipeline_statistics_query(self, query_set: WGPUQuerySetHandle, query_index: UInt32):
        self._lib[].compute_pass_begin_pipeline_statistics_query(self._handle, query_set, query_index)

    def begin_pipeline_statistics_query(self, query_set: QuerySet, query_index: UInt32):
        """Wrapper-first overload — accepts RAII QuerySet directly."""
        self._lib[].compute_pass_begin_pipeline_statistics_query(
            self._handle, query_set.handle().raw, query_index
        )

    def end_pipeline_statistics_query(self):
        self._lib[].compute_pass_end_pipeline_statistics_query(self._handle)

    def write_timestamp(self, query_set: WGPUQuerySetHandle, query_index: UInt32):
        self._lib[].compute_pass_write_timestamp(self._handle, query_set, query_index)

    def write_timestamp(self, query_set: QuerySet, query_index: UInt32):
        """Wrapper-first overload — accepts RAII QuerySet directly."""
        self._lib[].compute_pass_write_timestamp(self._handle, query_set.handle().raw, query_index)
