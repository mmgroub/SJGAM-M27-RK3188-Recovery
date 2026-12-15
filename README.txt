======================================================================
  SJGAM M27 (RK3188 - SD-Only Revision) Recovery & Flash Guide
======================================================================

1. COMPATIBILITY & HARDWARE INFO
----------------------------------------------------------------------
This image is extracted directly from a working stock SD card for the
recent SJGAM M27 hardware revision:
  - SoC: Rockchip RK3188 (PID 0x310B)
  - Board Model: rk30sdk (MACHINE_ID: 007)
  - Storage: 0 MB internal eMMC/NAND (boots 100% from the SD card)
  - OS: Android 4.4.2 + SJGAM Retro Frontend
  - Hidden Boot Layout:
      * Sector 0      : MBR (FAT32 user partition starts at 1292 MB)
      * Sector 64     : Rockchip IDBlock (FlashData + FlashBoot)
      * Sector 0x2000 : Parameter table (4 MB offset)
      * 4 MB - 1292 MB: misc, kernel, boot, recovery, backup, cache,
                        userdata (512 MB), metadata, kpanic, system (512 MB)

NOTE: Do NOT use Rufus (Rufus rejects Rockchip raw images).
      Do NOT use old "DUMP_RK3188" AndroidTool packages if your board
      is the 0 MB internal flash SD-only revision.


2. INCLUDED FILES / VERSIONS
----------------------------------------------------------------------
  - m27_system_only.img (~1.26 GB / 1292 MB):
      Clean image containing ONLY the hidden Rockchip boot sectors +
      Android system partitions (no games/ROMs). Fits on any 4 GB,
      8 GB, 16 GB, 32 GB, or larger microSD card.
  - M27-Clean.7z (extract to folder `M27-Clean` next to `Flash_M27.bat`):
      SJGAM retro frontend, emulators, skins, and configs.
  - Flash_M27.bat + flash_m27.ps1:
      Zero-install Windows 10/11 flasher (uses built-in PowerShell +
      Win32 raw disk API; no Python or extra software needed).
      * Automatically flashes `m27_system_only.img`, resizes the FAT32
        partition to use the full remaining card space (up to 32 GB),
        formats it, assigns a drive letter, and copies `M27-Clean`!


3. HOW TO FLASH - OPTION A: Using Flash_M27.bat (Easiest on Windows)
----------------------------------------------------------------------
  1. Put `m27_system_only.img`, `Flash_M27.bat`, and `flash_m27.ps1`
     in the same folder.
  2. Insert your target microSD card (8 GB or larger recommended).
  3. Double-click `Flash_M27.bat` and accept the Administrator prompt.
  4. Check the disk list and type the Disk Number of your SD card
     (Disk 0 and Disk 1 are blocked automatically for safety).
  5. Type `YES` to confirm. The script will automatically clean old
     partitions, flash the image from Sector 0, and verify MBR,
     IDBlock (Sector 64), and PARM (Sector 0x2000).
  6. Wait for `SUCCESS! Verified raw SD write.`
     * Bonus: If you flash `m27_system_only.img` on a <=32 GB card,
       `Flash_M27.bat` will automatically format the full remaining
       space as FAT32, assign a drive letter, and even auto-copy
       the `M27-Clean` folder if you extracted it next to the script!


4. HOW TO FLASH - OPTION B: Without the Script (GUI / Mac / Linux)
----------------------------------------------------------------------
  - Windows (GUI):
      Use **balenaEtcher** (recommended) or **Win32 Disk Imager**
      (run Win32 Disk Imager as Administrator; if the card already has
      partitions, clean it first with `diskpart -> select disk X -> clean`,
      create a FAT32 partition, then write `m27_system_only.img`).
      * If balenaEtcher warns about partition table, click Continue.
  - macOS / Linux (Terminal):
      1. Find your SD card device (`diskutil list` on Mac, `lsblk` on Linux).
      2. Unmount it (`diskutil unmountDisk /dev/diskX`).
      3. Flash raw image:
         Mac  : `sudo dd if=m27_system_only.img of=/dev/rdiskX bs=1m status=progress`
         Linux: `sudo dd if=m27_system_only.img of=/dev/sdX bs=1M status=progress conv=fsync`
      4. Run `sync` and eject safely.


5. AFTER FLASHING: CREATE THE FAT32 GAMES PARTITION (REQUIRED!)
----------------------------------------------------------------------
Because `m27_system_only.img` only writes the first 1292 MB (system):
  1. Open **Disk Management** on Windows (`Win + X` -> Disk Management).
  2. Find your SD card. You will see:
       - 1292 MB Unallocated at the start (HIDDEN SYSTEM - DO NOT TOUCH!)
       - A second partition to the right of it (RAW / FAT32).
  3. If you used `Flash_M27.bat`, it already auto-fitted the second
     partition to your card size: just right-click it -> **Format** ->
     choose **FAT32** (if >32 GB, use GUIFormat).
     * If the formatted partition does not appear in File Explorer,
       right-click it in Disk Management -> **Change Drive Letter and
       Paths** -> **Add** a drive letter (e.g. `E:`).
     (If you flashed manually with Win32 Disk Imager / balenaEtcher on
     a card smaller than 16 GB and it shows all Unallocated, use
     DiskGenius to create a FAT32 partition starting at 1292 MB).
  4. Extract `M27-Clean.7z` and copy the emulator/UI folders (`cores`,
     `skin`, `Android`, `roms`, `emu.cfg`, etc.) onto this FAT32 drive.
     (You can use `M27Tools-OM-v2.1.2` to manage/add games).
  5. Safely eject the SD card, insert it into the SJGAM M27 (with USB
     cable unplugged), and power it on!


6. ADDING GAMES & UPDATING THE GAME LIST (M27Tools-OM-v2.1.2)
----------------------------------------------------------------------
IMPORTANT: Simply copying ROM files onto the SD card is NOT enough!
The SJGAM M27 frontend reads its game list and emulator database
(`data.pud`) rather than scanning folders live on boot.

  1. Copy your game ROM files into the matching console folders inside
     `roms\` on the FAT32 partition (for example: `roms\gba\`,
     `roms\ps1\`, `roms\snes\`, `roms\nes\`, etc.).
  2. Run `M27Tools-OM-v2.1.2` (or `GameListGenerator-OM.exe` from the
     SD card root) on your Windows PC and select your SD card's FAT32
     drive letter (e.g. `E:\`).
  3. Use the tool to update/rebuild the game database (`data.pud` /
     schema) so the emulators and your newly added games appear in the
     M27 menu.
  4. Safely eject the SD card before inserting it into the console.


7. TROUBLESHOOTING
----------------------------------------------------------------------
  - Black screen + MASKROM in Device Manager (no SD / bad SD):
      The console could not read Sector 64 (IDBlock). Try a reliable
      8 GB - 32 GB Class 10 microSD card and re-flash from Sector 0.
  - Windows asks "You need to format the disk":
      Click CANCEL on the 1292 MB system area; only format the second
      user partition as FAT32 as described in Step 5.
======================================================================
