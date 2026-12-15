import ctypes
from ctypes import wintypes
import os
import subprocess
import sys
import traceback

IMG_PATH = r"D:\m27_system_only.img"
CHUNK_SIZE = 1024 * 1024  # 1 MB

GENERIC_READ = 0x80000000
GENERIC_WRITE = 0x40000000
FILE_SHARE_READ = 0x00000001
FILE_SHARE_WRITE = 0x00000002
OPEN_EXISTING = 3
FILE_FLAG_WRITE_THROUGH = 0x80000000
INVALID_HANDLE_VALUE = ctypes.c_void_p(-1).value

kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
kernel32.CreateFileW.restype = wintypes.HANDLE
kernel32.CreateFileW.argtypes = [
    wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD,
    ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE
]
kernel32.WriteFile.restype = wintypes.BOOL
kernel32.WriteFile.argtypes = [
    wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD,
    ctypes.POINTER(wintypes.DWORD), ctypes.c_void_p
]
kernel32.ReadFile.restype = wintypes.BOOL
kernel32.ReadFile.argtypes = [
    wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD,
    ctypes.POINTER(wintypes.DWORD), ctypes.c_void_p
]
kernel32.SetFilePointerEx.restype = wintypes.BOOL
kernel32.SetFilePointerEx.argtypes = [
    wintypes.HANDLE, ctypes.c_longlong, ctypes.POINTER(ctypes.c_longlong), wintypes.DWORD
]
kernel32.CloseHandle.restype = wintypes.BOOL
kernel32.CloseHandle.argtypes = [wintypes.HANDLE]


def list_disks():
    cmd = [
        "powershell", "-NoProfile", "-Command",
        "Get-Disk | Select-Object Number,FriendlyName,BusType,Size,PartitionStyle | ConvertTo-Csv -NoTypeInformation"
    ]
    out = subprocess.check_output(cmd, text=True)
    print("\n=== Disks detected ===")
    for line in out.strip().splitlines():
        print(" ", line)
    print()


def win32_seek(handle, offset: int):
    new_pos = ctypes.c_longlong(0)
    if not kernel32.SetFilePointerEx(handle, offset, ctypes.byref(new_pos), 0):
        raise ctypes.WinError(ctypes.get_last_error())


def win32_read(handle, size: int) -> bytes:
    buf = ctypes.create_string_buffer(size)
    read_bytes = wintypes.DWORD(0)
    if not kernel32.ReadFile(handle, buf, size, ctypes.byref(read_bytes), None):
        raise ctypes.WinError(ctypes.get_last_error())
    return buf.raw[:read_bytes.value]


def main():
    if not os.path.exists(IMG_PATH):
        print(f"ERROR: Image not found: {IMG_PATH}")
        sys.exit(1)

    list_disks()
    disk_num = input("Enter the Disk Number of your SD card (e.g. 2): ").strip()
    if not disk_num.isdigit():
        print("Invalid disk number.")
        sys.exit(1)

    disk_num_int = int(disk_num)
    if disk_num_int in (0, 1):
        print("SAFETY BLOCK: Disk 0 and Disk 1 are internal drives. Aborting!")
        sys.exit(1)

    check_cmd = [
        "powershell", "-NoProfile", "-Command",
        f"$d = Get-Disk -Number {disk_num_int}; \"$($d.BusType)|$($d.Size)|$($d.FriendlyName)\""
    ]
    info = subprocess.check_output(check_cmd, text=True).strip()
    bus_type, size_str, name = info.split("|", 2)
    size_gb = int(size_str) / (1024 ** 3)
    print(f"Selected Disk {disk_num_int}: {name} | Bus={bus_type} | Size={size_gb:.2f} GB")

    is_card_reader = "CARD READER" in name.upper() or bus_type.upper() in ("USB", "SD", "MMC")
    if not is_card_reader or size_gb > 64:
        print(f"SAFETY BLOCK: Selected disk (Bus={bus_type}, Size={size_gb:.2f} GB) does not look like a <=64GB SD/USB card. Aborting!")
        sys.exit(1)

    confirm = input(f"Type YES to overwrite Disk {disk_num_int} with m27_system_only.img: ").strip()
    if confirm.upper() != "YES":
        print("Cancelled.")
        sys.exit(0)

    phys_path = rf"\\.\PhysicalDrive{disk_num_int}"
    total_size = os.path.getsize(IMG_PATH)

    handle = kernel32.CreateFileW(
        phys_path,
        GENERIC_READ | GENERIC_WRITE,
        FILE_SHARE_READ | FILE_SHARE_WRITE,
        None,
        OPEN_EXISTING,
        FILE_FLAG_WRITE_THROUGH,
        None,
    )
    if handle == INVALID_HANDLE_VALUE:
        raise ctypes.WinError(ctypes.get_last_error())

    print(f"\nWriting {total_size / (1024*1024):.1f} MB to {phys_path}...")
    try:
        win32_seek(handle, 0)
        written = 0
        with open(IMG_PATH, "rb") as src:
            while True:
                buf = src.read(CHUNK_SIZE)
                if not buf:
                    break
                if len(buf) % 512 != 0:
                    buf = buf.ljust(((len(buf) + 511) // 512) * 512, b"\x00")
                bytes_written = wintypes.DWORD(0)
                if not kernel32.WriteFile(handle, buf, len(buf), ctypes.byref(bytes_written), None):
                    raise ctypes.WinError(ctypes.get_last_error())
                written += bytes_written.value
                pct = min(100.0, written * 100.0 / total_size)
                print(f"\r  Progress: {pct:5.1f}% ({written // (1024*1024)} MB)", end="", flush=True)

        print("\n\nVerifying MBR, Sector 64 (IDBlock), and Sector 0x2000 (PARM)...")
        win32_seek(handle, 0)
        sec0 = win32_read(handle, 512)
        win32_seek(handle, 64 * 512)
        sec64 = win32_read(handle, 512)
        win32_seek(handle, 0x2000 * 512)
        sec_parm = win32_read(handle, 512)

        print("  MBR signature@510      :", sec0[510:512].hex(" "))
        print("  Sector 64 first 8 bytes:", sec64[:8].hex(" "))
        print("  Sector 0x2000 magic    :", sec_parm[:4])
        if sec0[510:512] == b"\x55\xaa" and sec_parm[:4] == b"PARM":
            print("\nSUCCESS! Verified raw SD write.")
        else:
            print("\nWARNING: Verification failed!")
    finally:
        kernel32.CloseHandle(handle)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        print("\n=== ERROR OCCURRED ===")
        traceback.print_exc()
    finally:
        input("\nPress Enter to exit...")
