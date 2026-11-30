"""Native input and capture for a TDAT-owned Flutter window."""

from contextlib import contextmanager
import ctypes as C
from ctypes import wintypes as W
import struct
import sys
import time
import zlib


class Mouse(C.Structure):
    _fields_ = [("x", W.LONG), ("y", W.LONG), ("data", W.DWORD),
                ("flags", W.DWORD), ("time", W.DWORD), ("extra", C.c_size_t)]


class Keyboard(C.Structure):
    _fields_ = [("key", W.WORD), ("scan", W.WORD), ("flags", W.DWORD),
                ("time", W.DWORD), ("extra", C.c_size_t)]


class Payload(C.Union):
    _fields_ = [("mouse", Mouse), ("keyboard", Keyboard)]


class Input(C.Structure):
    _fields_ = [("kind", W.DWORD), ("data", Payload)]


# Bounded allowlist. This is direct input, never shell or clipboard execution.
KEYS = {"Escape": 0x1B, "Backspace": 8, "Tab": 9, "Enter": 13, "Control": 0xA2,
        "Shift": 0xA0, "A": 65, "Z": 90, "Y": 89,
        "Left": 37, "Up": 38, "Right": 39, "Down": 40}


def bind(dll, name, result, *args):
    function = getattr(dll, name)
    function.restype = result
    function.argtypes = args
    return function


class ForegroundUnavailable(Exception):
    """The interactive prerequisite failed before any physical input."""


@contextmanager
def reserve_foreground():
    kernel = C.WinDLL("kernel32", use_last_error=True)
    make = bind(kernel, "CreateMutexW", W.HANDLE, W.LPVOID, W.BOOL, W.LPCWSTR)
    wait = bind(kernel, "WaitForSingleObject", W.DWORD, W.HANDLE, W.DWORD)
    release = bind(kernel, "ReleaseMutex", W.BOOL, W.HANDLE)
    close = bind(kernel, "CloseHandle", W.BOOL, W.HANDLE)
    mutex = make(None, False, r"Local\Todorbit.TDAT.ForegroundInput")
    if not mutex:
        raise ForegroundUnavailable("Could not open the TDAT foreground lock.")
    try:
        if wait(mutex, 0) not in (0, 0x80):
            raise ForegroundUnavailable("Another TDAT session owns foreground input.")
        try:
            yield
        finally:
            release(mutex)
    finally:
        close(mutex)


class Desktop:
    def __init__(self, pid, hwnd):
        self.pid, self.hwnd = pid, hwnd
        self.user = C.WinDLL("user32", use_last_error=True)
        self.dpi = bind(self.user, "SetThreadDpiAwarenessContext", W.HANDLE, W.HANDLE)
        self.owner = bind(self.user, "GetWindowThreadProcessId", W.DWORD, W.HWND, C.POINTER(W.DWORD))
        self.foreground = bind(self.user, "GetForegroundWindow", W.HWND)
        self.root = bind(self.user, "GetAncestor", W.HWND, W.HWND, W.UINT)
        self.at = bind(self.user, "WindowFromPoint", W.HWND, W.POINT)
        self.bounds = bind(self.user, "GetClientRect", W.BOOL, W.HWND, C.POINTER(W.RECT))
        self.to_screen = bind(self.user, "ClientToScreen", W.BOOL, W.HWND, C.POINTER(W.POINT))
        self.cursor = bind(self.user, "GetCursorPos", W.BOOL, C.POINTER(W.POINT))
        self.down = bind(self.user, "GetAsyncKeyState", W.SHORT, C.c_int)
        self.metric = bind(self.user, "GetSystemMetrics", C.c_int, C.c_int)
        self.scan_code = bind(self.user, "MapVirtualKeyW", W.UINT, W.UINT, W.UINT)
        self.send = bind(self.user, "SendInput", W.UINT, W.UINT, C.POINTER(Input), C.c_int)
        self.message = bind(self.user, "PostMessageW", W.BOOL, W.HWND, W.UINT,
                            W.WPARAM, W.LPARAM)

    @contextmanager
    def physical_pixels(self):
        previous = self.dpi(C.c_void_p(-4))
        if not previous:
            raise RuntimeError("Could not enter per-monitor DPI coordinates.")
        try:
            yield
        finally:
            self.dpi(previous)

    @contextmanager
    def ready_for_input(self, activate=False):
        with self.physical_pixels():
            if activate and self.foreground() != self.hwnd and self.owns(self.hwnd):
                set_foreground = bind(self.user, "SetForegroundWindow", W.BOOL, W.HWND)
                set_foreground(self.hwnd)
                deadline = time.monotonic() + 0.5
                while self.foreground() != self.hwnd and time.monotonic() < deadline:
                    time.sleep(0.02)
                if self.foreground() != self.hwnd:
                    raise ForegroundUnavailable(
                        "Windows denied foreground activation. Run in an interactive desktop "
                        "and keep the isolated window foreground."
                    )
            self.guard()
            if any(self.down(key) < 0 for key in (1, 2, 4, 16, 17, 18, 91, 92)):
                raise RuntimeError("Release physical buttons and modifiers before input.")
            yield

    def owns(self, window):
        owner = W.DWORD()
        return bool(self.owner(window, C.byref(owner)) and owner.value == self.pid)

    def flutter_child(self):
        find = bind(self.user, "FindWindowExW", W.HWND, W.HWND, W.HWND, W.LPCWSTR, W.LPCWSTR)
        window = find(self.hwnd, None, "FLUTTERVIEW", None)
        if not self.owns(self.hwnd) or not self.owns(window):
            raise RuntimeError("The owned window has no Flutter child.")
        return window

    def guard(self, point=None):
        if not self.owns(self.hwnd) or self.foreground() != self.hwnd:
            raise RuntimeError("Lost focus or the isolated Todorbit window is not foreground.")
        if point is not None:
            hit = self.at(W.POINT(*point))
            if not self.owns(hit) or self.root(hit, 2) != self.hwnd:
                raise RuntimeError("Input point is outside or obscured in the isolated window.")

    def close(self):
        if not self.owns(self.hwnd) or not self.message(self.hwnd, 0x10, 0, 0):
            raise RuntimeError("Cannot close a window outside the controlled session.")

    def client(self):
        rect, origin = W.RECT(), W.POINT()
        if not self.bounds(self.hwnd, C.byref(rect)) or not self.to_screen(self.hwnd, C.byref(origin)):
            raise RuntimeError("Could not read the isolated window client area.")
        return origin.x, origin.y, rect.right, rect.bottom

    def point(self, relative):
        left, top, width, height = self.client()
        x, y = relative
        if not (0 <= x < width and 0 <= y < height):
            raise ValueError("Coordinates must be in client pixels.")
        return left + x, top + y

    def inject(self, records):
        data = (Input * len(records))(*records)
        if self.send(len(records), data, C.sizeof(Input)) != len(records):
            raise RuntimeError("SendInput did not accept the full input batch.")

    @staticmethod
    def mouse(flags, x=0, y=0, data=0):
        return Input(0, Payload(mouse=Mouse(x, y, data, flags, 0, 0)))

    @staticmethod
    def keyboard(key, flags=0, scan=0):
        return Input(1, Payload(keyboard=Keyboard(key, scan, flags, 0, 0)))

    def move(self, point):
        self.guard(point)
        left, top, width, height = [self.metric(i) for i in (76, 77, 78, 79)]
        x, y = point
        if not (left <= x < left + width and top <= y < top + height):
            raise RuntimeError("Input point is outside the virtual desktop.")
        self.inject([self.mouse(0xC001, ((x - left) * 65536 + 32768) // width,
                               ((y - top) * 65536 + 32768) // height)])

    def guard_cursor(self, point):
        cursor = W.POINT()
        self.guard(point)
        if not self.cursor(C.byref(cursor)) or max(abs(cursor.x - point[0]), abs(cursor.y - point[1])) > 1:
            raise RuntimeError("Physical cursor moved during TDAT input.")

    def shortcut(self, keys):
        if not keys or len(keys) != len(set(keys)):
            raise ValueError("Supply a nonempty shortcut without duplicate keys.")
        scans = [self.scan_code(KEYS[key], 4) for key in keys]
        if any(not scan for scan in scans):
            raise RuntimeError("Windows could not map a shortcut key to a scan code.")
        pushed = []
        try:
            for scan in scans:
                self.guard()
                flags = 8 | (1 if scan >> 8 == 0xE0 else 0)
                pushed.append((flags, scan & 0xFF))
                self.inject([self.keyboard(0, *pushed[-1])])
            # Flutter's Windows key bridge must observe the modifier while the
            # target processes the key-down event.
            time.sleep(0.045)
            self.guard()
        finally:
            if pushed:
                self.inject([self.keyboard(0, flags | 2, scan)
                             for flags, scan in reversed(pushed)])

    def text(self, value):
        encoded = value.encode("utf-16-le")
        for (unit,) in struct.iter_unpack("<H", encoded):
            self.guard()
            try:
                self.inject([self.keyboard(0, 4, unit)])
            finally:
                self.inject([self.keyboard(0, 6, unit)])

    def pointer(self, points, hold_ms=0, cancel=False, scroll=0, active=None):
        start = points[0]
        self.move(start)
        self.guard_cursor(start)
        if scroll:
            self.inject([self.mouse(0x0800, data=scroll * 120)])
            return
        try:
            self.inject([self.mouse(2)])
            self.pause_at(start, max(64, hold_ms))
            previous = start
            for point in points[1:]:
                self.guard_cursor(previous)
                self.move(point)
                self.pause_at(point, 28)
                previous = point
            self.guard_cursor(previous)
            if active:
                active()
                self.guard_cursor(previous)
            if cancel:
                self.shortcut(["Escape"])
                self.pause_at(previous, 100)
        finally:
            # Release only the button injected by this action, including on focus loss.
            self.inject([self.mouse(4)])

    def pause_at(self, point, milliseconds):
        until = time.monotonic() + milliseconds / 1000
        while time.monotonic() < until:
            self.guard_cursor(point)
            time.sleep(min(0.02, max(0, until - time.monotonic())))

    def screenshot(self):
        """Capture this window's client surface using PrintWindow, without activation."""
        with self.physical_pixels():
            if not self.owns(self.hwnd):
                raise RuntimeError("Cannot capture a window outside the controlled session.")
            _, _, width, height = self.client()
            if not (0 < width <= 4096 and 0 < height <= 4096):
                raise RuntimeError("Client dimensions are outside the capture limit.")
            gdi = C.WinDLL("gdi32", use_last_error=True)
            make_dc = bind(gdi, "CreateCompatibleDC", W.HDC, W.HDC)
            drop_dc = bind(gdi, "DeleteDC", W.BOOL, W.HDC)
            make_bitmap = bind(gdi, "CreateDIBSection", W.HBITMAP, W.HDC, W.LPVOID,
                               W.UINT, C.POINTER(W.LPVOID), W.HANDLE, W.DWORD)
            select = bind(gdi, "SelectObject", W.HANDLE, W.HDC, W.HANDLE)
            drop = bind(gdi, "DeleteObject", W.BOOL, W.HANDLE)
            print_window = bind(self.user, "PrintWindow", W.BOOL, W.HWND, W.HDC, W.UINT)
            bits = W.LPVOID()
            header = C.create_string_buffer(struct.pack(
                "<IiiHHIIiiII", 40, width, -height, 1, 32, 0, 0, 0, 0, 0, 0))
            dc = make_dc(None)
            if not dc:
                raise RuntimeError("Could not create a screenshot device context.")
            bitmap = make_bitmap(dc, header, 0, C.byref(bits), None, 0)
            old = select(dc, bitmap) if bitmap else None
            try:
                if not old or not print_window(self.hwnd, dc, 3):
                    raise RuntimeError("PrintWindow failed for the isolated client.")
                pixels = C.string_at(bits, width * height * 4)
                if not any(pixels[0::4]) and not any(pixels[1::4]) and not any(pixels[2::4]):
                    raise RuntimeError("PrintWindow returned a blank client surface.")
                return png(pixels, width, height)
            finally:
                if old:
                    select(dc, old)
                if bitmap:
                    drop(bitmap)
                drop_dc(dc)


def png(pixels, width, height):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    rgb = bytearray(width * height * 3)
    rgb[0::3], rgb[1::3], rgb[2::3] = pixels[2::4], pixels[1::4], pixels[0::4]
    stride = width * 3
    rows = b"".join(b"\x00" + rgb[i:i + stride] for i in range(0, len(rgb), stride))
    return (b"\x89PNG\r\n\x1a\n" +
            chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)) +
            chunk(b"IDAT", zlib.compress(rows, 4)) + chunk(b"IEND", b""))

if __name__ == "__main__":
    try:
        sys.stdout.buffer.write(Desktop(int(sys.argv[1]), int(sys.argv[2])).screenshot())
    except Exception as error:
        sys.exit(str(error))
