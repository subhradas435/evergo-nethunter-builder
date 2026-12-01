# Kali NetHunter Kernel Builder for Redmi Note 11T 5G (`evergo` / MT6833 / 4.14.186)

Automated **GitHub Actions** builder for a Kali NetHunter kernel targeting **Xiaomi Redmi Note 11T 5G (`evergo`, MT6833, Linux `4.14.186`, Android 12)** with **both** external Realtek USB Wi-Fi drivers compiled as matching loadable kernel modules (`.ko`):

- **`88XXau.ko`** (`aircrack-ng/rtl8812au`, branch `v5.6.4.2`) — RTL8812AU / RTL8821AU / RTL8814AU (monitor mode + packet injection)
- **`88x2bu.ko`** (`morrownr/88x2bu-20210702`, branch `main`) — RTL8812BU / RTL8822BU (monitor mode + packet injection)

> **Why `.ko` modules instead of both built-in (`=y`)?**  
> Realtek's vendor `rtl8812au` and `rtl88x2bu` trees define identical global C symbol names (`rtw_*`, `phydm_*`, `hal_*`). Linking both as `=y` into `vmlinux` causes duplicate-symbol linker errors. Compiling both as `.ko` modules against your exact kernel build lets you use **both** chipsets cleanly, packaged inside a ready-to-flash **Magisk module zip**.

---

## Before Pushing to GitHub (Required 1-Step Copy)

Copy your extracted `stock_defconfig` from Desktop into `configs/stock_defconfig` inside this folder:

```powershell
copy C:\Users\Subhrarup\Desktop\stock_defconfig C:\Users\Subhrarup\Desktop\evergo-nethunter-builder\configs\stock_defconfig
```

*(If `configs/stock_defconfig` is omitted, the workflow falls back to any `evergo`/`mt6833` defconfig in the kernel repo if present, though using your extracted `stock_defconfig` is strongly recommended to match `V816.0.1.0.TGBINXM`.)*

---

## How to Build on GitHub Actions

1. Create a new GitHub repository (public or private) and upload/push everything inside `evergo-nethunter-builder/`.
2. Open the **Actions** tab in your GitHub repository.
3. Select **Build Kali NetHunter Kernel (evergo + RTL AU & BU)** -> click **Run workflow**.
4. Leave defaults (or customize `kernel_repo` / `kernel_branch` / driver repos) and click **Run workflow**.
5. When complete, download the artifact **`NetHunter-evergo-RTL-AU-BU-<run_number>`**, which contains:
   - `NetHunter-evergo-4.14.186-RTL-AU-BU-*.zip` — **AnyKernel3 flashable kernel zip** (preserves your Magisk ramdisk, cmdline, and dtb)
   - `Evergo-RTL-AU-BU-Magisk-*.zip` — **Magisk systemless module** containing `88XXau.ko` and `88x2bu.ko` (auto-loads on boot via `service.sh`)
   - `88XXau.ko`, `88x2bu.ko` — standalone modules
   - `Image.gz-dtb`, `final.config` — raw kernel image and merged `.config`

---

## Flashing & Testing Safely

1. **Back up first:** Keep your existing `boot_a.img` and `boot_b.img` backups!
2. **Flash Kernel (AnyKernel3):** Flash `NetHunter-evergo-4.14.186-RTL-AU-BU-*.zip` in Custom Recovery (OrangeFox/TWRP) or via Franco Kernel Manager / Horizon Kernel Flasher (root).
   - If your bootloader/AVB blocks modified boot on your slot, flash `vbmeta` with `--disable-verity --disable-verification`.
3. **Install RTL AU + BU Drivers:** Flash `Evergo-RTL-AU-BU-Magisk-*.zip` in **Magisk** -> Modules -> Install from storage, then reboot.
4. **Verify in NetHunter Terminal / ADB (`su`):**
   ```sh
   uname -r
   lsmod | grep -E "88XXau|88x2bu"
   # Or manually load if needed:
   insmod /data/adb/modules/evergo_nethunter_rtl/system/vendor/lib/modules/88XXau.ko
   insmod /data/adb/modules/evergo_nethunter_rtl/system/vendor/lib/modules/88x2bu.ko
   ip link
   ```
   Test monitor mode & injection (`wlan1` = your external OTG adapter):
   ```sh
   ip link set wlan1 down
   iw dev wlan1 set type monitor
   ip link set wlan1 up
   aireplay-ng --test wlan1
   ```

---

## What's Enabled in `configs/nethunter_evergo.config`

- **Chroot & IPC:** `CONFIG_SYSVIPC=y`, `CONFIG_POSIX_MQUEUE=y`, `CONFIG_IPC_NS=y`, `CONFIG_USER_NS=y`, `CONFIG_BINFMT_MISC=y`, `CONFIG_TMPFS_POSIX_ACL=y`, `CONFIG_CIFS=y`, `CONFIG_NFS_FS=y`
- **Wi-Fi Monitor/Injection:** `CONFIG_MAC80211=y`, `CONFIG_CFG80211_WEXT=y`, `CONFIG_RFKILL=y`, Kali `add-wifi-injection-4.14.patch`, plus in-tree Atheros/Ralink/Realtek/MediaTek USB drivers
- **Bluetooth / BadBT:** `CONFIG_BT=y`, `CONFIG_BT_RFCOMM=y`, `CONFIG_BT_HIDP=y`, `CONFIG_BT_HCIBTUSB=y`, `CONFIG_BT_HCIVHCI=y`
- **USB Gadget & Hardware:** `CONFIG_USB_CONFIGFS_F_HID=y` (already in stock), `CONFIG_USB_CONFIGFS_ECM/NCM/EEM/UVC=y`, `CONFIG_USB_ACM=y`, `CONFIG_USB_SERIAL_*`, `CONFIG_USB_MON=y`, `CONFIG_DVB_USB_RTL28XXU=y`, `CONFIG_CAN=y`
- **CFI Compatibility:** `CONFIG_CFI_PERMISSIVE=y` so out-of-tree Realtek `.ko` drivers do not trigger strict Clang CFI panics on 4.14.
