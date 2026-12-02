"""Start a portable process suspended and bind its entire tree to a Windows Job."""

import ctypes as C
from ctypes import wintypes as W
import subprocess
import time

from tools.dev.app_automation.windows_desktop import bind


class BasicLimits(C.Structure):
    _fields_ = [("perProcessTime", C.c_int64), ("perJobTime", C.c_int64),
                ("flags", W.DWORD), ("minWorkingSet", C.c_size_t),
                ("maxWorkingSet", C.c_size_t), ("activeLimit", W.DWORD),
                ("affinity", C.c_size_t), ("priority", W.DWORD), ("scheduling", W.DWORD)]


class ExtendedLimits(C.Structure):
    _fields_ = [("basic", BasicLimits), ("io", C.c_uint64 * 6),
                ("memory", C.c_size_t * 4)]


class Accounting(C.Structure):
    _fields_ = [("time", C.c_int64 * 4), ("faults", W.DWORD), ("total", W.DWORD),
                ("active", W.DWORD), ("terminated", W.DWORD)]


class OwnedProcess:
    def __init__(self, binary, env, arguments):
        import _winapi as api

        self.api = api
        self.binary = binary
        kernel = C.WinDLL("kernel32", use_last_error=True)
        create = bind(kernel, "CreateJobObjectW", W.HANDLE, W.LPVOID, W.LPCWSTR)
        configure = bind(kernel, "SetInformationJobObject", W.BOOL, W.HANDLE,
                         C.c_int, W.LPVOID, W.DWORD)
        assign = bind(kernel, "AssignProcessToJobObject", W.BOOL, W.HANDLE, W.HANDLE)
        resume = bind(kernel, "ResumeThread", W.DWORD, W.HANDLE)
        self.terminate_job = bind(kernel, "TerminateJobObject", W.BOOL, W.HANDLE, W.UINT)
        self.query = bind(kernel, "QueryInformationJobObject", W.BOOL, W.HANDLE,
                          C.c_int, W.LPVOID, W.DWORD, W.LPDWORD)
        self.job = create(None, None)
        if not self.job:
            raise C.WinError(C.get_last_error())
        self.handle = None
        try:
            limits = ExtendedLimits()
            limits.basic.flags = 0x2000  # JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
            if not configure(self.job, 9, C.byref(limits), C.sizeof(limits)):
                raise C.WinError(C.get_last_error())
            flags = 0x00000004 | subprocess.CREATE_NO_WINDOW
            self.handle, thread, self.pid, _ = api.CreateProcess(
                str(binary), subprocess.list2cmdline([str(binary), *arguments]),
                None, None, False, flags, env, str(binary.parent), subprocess.STARTUPINFO(),
            )
            try:
                if not assign(self.job, self.handle) or resume(thread) == 0xFFFFFFFF:
                    raise C.WinError(C.get_last_error())
            except BaseException:
                api.TerminateProcess(self.handle, 1)
                self.wait(timeout=4)
                raise
            finally:
                api.CloseHandle(thread)
        except BaseException:
            if self.handle is not None:
                api.CloseHandle(self.handle)
            api.CloseHandle(self.job)
            raise

    def poll(self):
        if self.api.WaitForSingleObject(self.handle, 0) == 0:
            return self.api.GetExitCodeProcess(self.handle)
        return None

    @property
    def returncode(self):
        return self.poll()

    def wait(self, timeout):
        if self.api.WaitForSingleObject(self.handle, round(timeout * 1000)) != 0:
            raise subprocess.TimeoutExpired(str(self.binary), timeout)
        return self.api.GetExitCodeProcess(self.handle)

    def close(self):
        try:
            if not self.terminate_job(self.job, 1):
                raise C.WinError(C.get_last_error())
            deadline = time.monotonic() + 6
            accounting = Accounting()
            while time.monotonic() < deadline:
                if not self.query(self.job, 1, C.byref(accounting), C.sizeof(accounting), None):
                    raise C.WinError(C.get_last_error())
                if accounting.active == 0:
                    return
                time.sleep(0.05)
            raise RuntimeError("The TDAT job still has active processes after termination.")
        finally:
            self.api.CloseHandle(self.handle)
            self.api.CloseHandle(self.job)
