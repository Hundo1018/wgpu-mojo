"""Must FAIL to compile: two kinds of handle are two types.

Run by scripts/check-compile.sh, which expects one "cannot be converted from"
error per function below.
"""

from wgpu._backend.wgpu_native.handles import BufferHandle, TextureHandle, TextureViewHandle


def takes_view(view: TextureViewHandle):
    pass


def buffer_as_view(buffer: BufferHandle):
    takes_view(buffer)


def texture_as_view(texture: TextureHandle):
    takes_view(texture)


def main():
    pass
