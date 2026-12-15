# SJGAM M27 (RK3188 - SD-Only Revision) Recovery & Flasher

Unbrick & stock SD recovery package for the recent **SJGAM M27** handheld console revision (**Rockchip RK3188**, **0 MB internal eMMC/NAND** — boots 100% from hidden sectors on the microSD card).

> If your M27 shows a **black screen**, drops straight into **MASKROM** (`PID 0x310B`), or failed after formatting the stock SD card or trying incompatible `DUMP_RK3188` / `RK3566` / `M18` images — this recovery restores it.

---

## Hardware & Boot Layout
- **SoC:** Rockchip RK3188 (`VID_2207&PID_310B`)
- **Board Model:** `rk30sdk` (`MACHINE_ID: 007`, physical power switch)
- **Internal Storage:** `0 MB` (boots 100% from SD card)
- **OS:** Android 4.4.2 + SJGAM Retro Frontend
- **Raw SD Card Layout:**
  - `Sector 0`: MBR (FAT32 user partition starts at `1292 MB`)
  - `Sector 64`: Rockchip `IDBlock` (`FlashData` + `FlashBoot`)
  - `Sector 0x2000` (`4 MB`): Rockchip `PARM` table
  - `4 MB – 1292 MB`: `misc`, `kernel`, `boot`, `recovery`, `backup`, `cache`, `userdata` (512 MB), `metadata`, `kpanic`, `system` (512 MB)

---

## Download
- **Full Recovery Package (`SJGAM-M27-RK3188-Recovery.rar`):** [Download from MediaFire](https://www.mediafire.com/file/xu6t3n3foasjleh/SJGAM-M27-RK3188-Recovery.rar/file)
  *(Also check the **Releases** tab if mirrored on GitHub).*

---

## Included Files
- **`m27_system_only.img`** (~1.26 GB / 1292 MB — download from **Releases**): Clean boot + Android system image (no large ROMs). Fits on any **4 GB / 8 GB / 16 GB / 32 GB+** microSD card.
- **`Flash_M27.bat`** + **`flash_m27.ps1`**: Zero-install Windows 10/11 flasher (built-in PowerShell + Win32 raw disk API; no Python or extra software required).
  - Automatically flashes `m27_system_only.img` from Sector 0.
  - Automatically resizes & formats the remaining space as **FAT32** (up to 32 GB) and assigns a drive letter.
  - Automatically copies **`M27-Clean`** if extracted in the same folder!
- **`M27-Clean.7z`** + **`M27Tools-OM-v2.1.2`**: SJGAM frontend, emulators, skins, and game database updater (download from **Releases**).

---

## How to Flash

### Option A: Using `Flash_M27.bat` (Easiest on Windows 10/11)
1. Download `m27_system_only.img` and `M27-Clean.7z` from the **Releases** tab.
2. Put `m27_system_only.img`, `Flash_M27.bat`, and `flash_m27.ps1` in the same folder. *(Optional: extract `M27-Clean.7z` into a folder named `M27-Clean` in the same directory so the script copies it automatically).*
3. Insert your microSD card (4 GB or larger).
4. Double-click **`Flash_M27.bat`** and accept the Administrator prompt.
5. Enter the **Disk Number** of your SD card (Disk 0 & Disk 1 are blocked for safety) and type `YES`.
6. Wait for `SUCCESS! Verified raw SD write.`

> **Note for >32 GB cards:** Windows cannot natively format >32 GB partitions as FAT32. Format the second partition using **GUIFormat**, then copy `M27-Clean` into it.

### Option B: Manual Flash (Windows GUI / macOS / Linux)
- **Windows:** Use **balenaEtcher** or **Win32 Disk Imager** (as Administrator). *Do NOT use Rufus.*
- **macOS / Linux:**
  ```bash
  # Mac:
  sudo dd if=m27_system_only.img of=/dev/rdiskX bs=1m status=progress
  # Linux:
  sudo dd if=m27_system_only.img of=/dev/sdX bs=1M status=progress conv=fsync
  ```
- After manual flashing, open **Disk Management** (or DiskGenius on <16 GB cards), format the **second** partition after the `1292 MB` hidden system area as **FAT32**, assign a drive letter, and copy `M27-Clean` contents onto it.

---

## Adding Games & Updating the Game List (`M27Tools-OM-v2.1.2`)
Simply copying ROMs onto the SD card is **not** enough — the M27 frontend reads its game list from `data.pud`.
1. Copy your ROMs into the matching folders inside `roms\` on the FAT32 drive (`roms\gba\`, `roms\ps1\`, `roms\snes\`, `roms\nes\`, etc.).
2. Run **`M27Tools-OM-v2.1.2`** (or `GameListGenerator-OM.exe`) and select your SD card's FAT32 drive letter.
3. Update/rebuild the game database (`data.pud`) so the emulators and new games appear in the menu.
4. Safely eject the SD card, insert it into the SJGAM M27 (USB cable unplugged), and power on.

---

## Author & Other Projects
Created & tested by **Mohamed Galal** ([GitHub @mmgroub](https://github.com/mmgroub))

If this unbricked your console, please give this repository a **Star ⭐**!

Check out my other tools and OS / hardware-repair projects:
- **Portfolio:** https://mohamedgalal.vercel.app/
- **CellNova OS:** https://cell-nova-os.vercel.app/
- **VoltFix OS:** https://voltfixos.vercel.app
- **FixPanel OS:** https://fixpanel-os-landingpage.vercel.app
- **Media Extractor API (iOS & Android):** https://mediaextractorapi-production.up.railway.app
- **Telegram Community (`MediaDlPro`):** https://t.me/MediaDlPro
- **Other Projects:** *Pulse Flow*, *Mobile Security Inspector*
