$ErrorActionPreference = "Stop"

# Find image files in the same folder as this script
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$imgs = @(Get-ChildItem -Path $scriptDir -Filter "*.img" | Sort-Object Name)
if ($imgs.Count -eq 0) {
    Write-Host "ERROR: No .img file found in $scriptDir" -ForegroundColor Red
    Write-Host "Put your .img file in this folder and run again."
    exit 1
} elseif ($imgs.Count -eq 1) {
    $imgPath = $imgs[0].FullName
} else {
    Write-Host "`n=== Select Image File to Flash ===" -ForegroundColor Yellow
    for ($i = 0; $i -lt $imgs.Count; $i++) {
        Write-Host ("  [{0}] {1} ({2:N2} MB)" -f ($i + 1), $imgs[$i].Name, ($imgs[$i].Length / 1MB))
    }
    $pick = Read-Host "Enter image number (1-$($imgs.Count))"
    if ($pick -notmatch '^\d+$' -or [int]$pick -lt 1 -or [int]$pick -gt $imgs.Count) {
        Write-Host "Invalid selection." -ForegroundColor Red
        exit 1
    }
    $imgPath = $imgs[[int]$pick - 1].FullName
}

Write-Host "Image file: $imgPath" -ForegroundColor Cyan
$imgSize = (Get-Item $imgPath).Length
Write-Host ("Image size: {0:N2} MB" -f ($imgSize / 1MB))

Write-Host "`n=== Disks Detected ===" -ForegroundColor Yellow
Get-Disk | Select-Object Number, FriendlyName, BusType, @{Name="SizeGB";Expression={[math]::Round($_.Size / 1GB, 2)}}, PartitionStyle | Format-Table -AutoSize

$diskInput = Read-Host "Enter the Disk Number of your SD card (e.g. 2)"
if ($diskInput -notmatch '^\d+$') {
    Write-Host "Invalid disk number." -ForegroundColor Red
    exit 1
}
$diskNum = [int]$diskInput
if ($diskNum -in 0, 1) {
    Write-Host "SAFETY BLOCK: Disk 0 and Disk 1 are internal system drives. Aborting!" -ForegroundColor Red
    exit 1
}

$disk = Get-Disk -Number $diskNum
$sizeGB = $disk.Size / 1GB
$isCard = ($disk.FriendlyName -match "CARD READER") -or ($disk.BusType -in "USB", "SD", "MMC")
if (-not $isCard -or $sizeGB -gt 64) {
    Write-Host ("SAFETY BLOCK: Disk {0} ({1}, Bus={2}, {3:N2} GB) is not a <=64GB SD/USB card." -f $diskNum, $disk.FriendlyName, $disk.BusType, $sizeGB) -ForegroundColor Red
    exit 1
}

Write-Host ("Selected Disk {0}: {1} ({2:N2} GB)" -f $diskNum, $disk.FriendlyName, $sizeGB) -ForegroundColor Green
$confirm = Read-Host "Type YES to wipe Disk $diskNum and write the image"
if ($confirm.ToUpper() -ne "YES") {
    Write-Host "Cancelled."
    exit 0
}

# Clean disk partitions automatically so Windows doesn't lock the drive
Write-Host "`nCleaning existing partitions on Disk $diskNum..."
Clear-Disk -Number $diskNum -RemoveData -RemoveOEM -Confirm:$false -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1

Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

public class RawDiskWriter {
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern SafeFileHandle CreateFileW(
        string lpFileName, uint dwDesiredAccess, uint dwShareMode,
        IntPtr lpSecurityAttributes, uint dwCreationDisposition,
        uint dwFlagsAndAttributes, IntPtr hTemplateFile);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool WriteFile(
        SafeFileHandle hFile, byte[] lpBuffer, uint nNumberOfBytesToWrite,
        out uint lpNumberOfBytesWritten, IntPtr lpOverlapped);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool ReadFile(
        SafeFileHandle hFile, byte[] lpBuffer, uint nNumberOfBytesToRead,
        out uint lpNumberOfBytesRead, IntPtr lpOverlapped);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetFilePointerEx(
        SafeFileHandle hFile, long liDistanceToMove, out long lpNewFilePointer, uint dwMoveMethod);

    public static void FlashAndVerify(string physPath, string imgPath, long totalDiskBytes) {
        const uint GENERIC_READ = 0x80000000;
        const uint GENERIC_WRITE = 0x40000000;
        const uint FILE_SHARE_READ = 1;
        const uint FILE_SHARE_WRITE = 2;
        const uint OPEN_EXISTING = 3;
        const uint FILE_FLAG_WRITE_THROUGH = 0x80000000;

        using (SafeFileHandle handle = CreateFileW(physPath, GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, IntPtr.Zero, OPEN_EXISTING, FILE_FLAG_WRITE_THROUGH, IntPtr.Zero)) {
            if (handle.IsInvalid) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());

            long pos;
            if (!SetFilePointerEx(handle, 0, out pos, 0)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());

            byte[] buf = new byte[1024 * 1024];
            long total = new FileInfo(imgPath).Length;
            long writtenTotal = 0;

            using (FileStream fs = new FileStream(imgPath, FileMode.Open, FileAccess.Read)) {
                int read;
                while ((read = fs.Read(buf, 0, buf.Length)) > 0) {
                    int aligned = ((read + 511) / 512) * 512;
                    if (aligned > read) Array.Clear(buf, read, aligned - read);
                    uint written;
                    if (!WriteFile(handle, buf, (uint)aligned, out written, IntPtr.Zero))
                        throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
                    writtenTotal += written;
                    double pct = Math.Min(100.0, writtenTotal * 100.0 / total);
                    Console.Write("\r  Progress: {0:F1}% ({1} MB / {2} MB)", pct, writtenTotal / (1024 * 1024), total / (1024 * 1024));
                }
            }

            Console.WriteLine("\n\nVerifying MBR, Sector 64 (IDBlock), and Sector 0x2000 (PARM)...");
            byte[] sec = new byte[512];
            uint r;

            SetFilePointerEx(handle, 0, out pos, 0);
            ReadFile(handle, sec, 512, out r, IntPtr.Zero);
            bool mbrOk = (sec[510] == 0x55 && sec[511] == 0xAA);

            // Auto-fit MBR partition 1 size to the actual target SD card size if it overflows
            if (mbrOk) {
                uint p1Start = BitConverter.ToUInt32(sec, 446 + 8);
                uint p1Size = BitConverter.ToUInt32(sec, 446 + 12);
                long diskSectors = totalDiskBytes / 512;
                if (p1Start > 0 && (long)p1Start + (long)p1Size > diskSectors && diskSectors > (long)p1Start + 2048) {
                    uint newSize = (uint)(diskSectors - p1Start - 2048);
                    Array.Copy(BitConverter.GetBytes(newSize), 0, sec, 446 + 12, 4);
                    SetFilePointerEx(handle, 0, out pos, 0);
                    uint w2;
                    WriteFile(handle, sec, 512, out w2, IntPtr.Zero);
                    Console.WriteLine("  Auto-fitted FAT32 partition size to " + (newSize * 512L / (1024L * 1024L)) + " MB for this card.");
                }
            }

            SetFilePointerEx(handle, 64L * 512L, out pos, 0);
            ReadFile(handle, sec, 512, out r, IntPtr.Zero);
            string idbHex = BitConverter.ToString(sec, 0, 8).Replace("-", " ");

            SetFilePointerEx(handle, 0x2000L * 512L, out pos, 0);
            ReadFile(handle, sec, 512, out r, IntPtr.Zero);
            string parmTag = System.Text.Encoding.ASCII.GetString(sec, 0, 4);

            Console.WriteLine("  MBR @ 510        : " + (mbrOk ? "55 AA (OK)" : "MISSING"));
            Console.WriteLine("  IDBlock @ Sec 64 : " + idbHex);
            Console.WriteLine("  PARM @ Sec 0x2000: " + parmTag);

            if (mbrOk && parmTag == "PARM") {
                Console.WriteLine("\nSUCCESS! Verified raw SD write.");
            } else {
                Console.WriteLine("\nWARNING: Verification failed!");
            }
        }
    }
}
"@

$physPath = "\\.\PhysicalDrive$diskNum"
[RawDiskWriter]::FlashAndVerify($physPath, $imgPath, [long]$disk.Size)
Update-Disk -Number $diskNum -ErrorAction SilentlyContinue

# If flashing m27_system_only.img, auto-format the full remaining space as FAT32 and copy M27-Clean if present
if ([System.IO.Path]::GetFileName($imgPath) -ieq "m27_system_only.img") {
    Write-Host "`nPreparing FAT32 data partition..." -ForegroundColor Yellow
    Start-Sleep -Seconds 2
    $part = Get-Partition -DiskNumber $diskNum -ErrorAction SilentlyContinue | Where-Object { $_.PartitionNumber -eq 1 }
    if ($null -ne $part) {
        if ($part.Size -le 32GB) {
            if (-not $part.DriveLetter) {
                $part | Add-PartitionAccessPath -AssignDriveLetter -ErrorAction SilentlyContinue
                Start-Sleep -Seconds 1
                $part = Get-Partition -DiskNumber $diskNum | Where-Object { $_.PartitionNumber -eq 1 }
            }
            Write-Host ("Formatting Partition 1 ({0:N2} GB) as FAT32..." -f ($part.Size / 1GB))
            $vol = Format-Volume -Partition $part -FileSystem FAT32 -NewFileSystemLabel "M27" -Confirm:$false
            $driveLetter = $vol.DriveLetter
            if (-not $driveLetter) {
                $part = Get-Partition -DiskNumber $diskNum | Where-Object { $_.PartitionNumber -eq 1 }
                $driveLetter = $part.DriveLetter
            }
            Write-Host ("FAT32 partition ready at {0}:\" -f $driveLetter) -ForegroundColor Green

            $cleanDir = $null
            foreach ($cand in @("M27-Clean", "M27-Clean.7z")) {
                $p = Join-Path $scriptDir $cand
                if (Test-Path $p -PathType Container) { $cleanDir = $p; break }
            }
            if ($null -ne $cleanDir -and $driveLetter) {
                Write-Host "Found '$cleanDir' - copying emulators & UI files to ${driveLetter}:\ ..." -ForegroundColor Cyan
                Copy-Item -Path (Join-Path $cleanDir "*") -Destination "${driveLetter}:\" -Recurse -Force
                Write-Host "All emulator & UI files copied! Card is 100% ready." -ForegroundColor Green
            } else {
                Write-Host "Tip: Extract M27-Clean.7z and copy its contents to ${driveLetter}:\" -ForegroundColor Yellow
            }
        } else {
            Write-Host "Note: Partition is > 32 GB. Format it as FAT32 using GUIFormat, then copy M27-Clean." -ForegroundColor Yellow
        }
    }
}
