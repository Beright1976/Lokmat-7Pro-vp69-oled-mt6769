# Engineering Whitepaper — TWRP 14.1 for LOKMAT APPLLP 7 Pro (`WP_C30_VP69_OLED`)

**Author:** Albert Pittman (`Beright1976`)  
**Target:** LOKMAT APPLLP 7 Pro (`WP_C30_VP69_OLED` / `C30` / `VP69`, MediaTek MT6768 / MT6769V/CB)  
**Platform:** Android 15 (API 35, FCM `202404`, GKI Linux `6.6.66-android15-8`, Virtual A/B, firmware V1.2 / `2026-08-05`)  
**Recovery Base:** TWRP 14.1 (`AP2A.240905.003`, `vendor_boot` v4)

---

## 1. Hardware & Partition Architecture

* **SoC & Kernel:** MediaTek MT6768 / MT6769V/CB (`arm64-v8a`), GKI Linux `6.6.66-android15-8`. The kernel (`boot`) and generic first-stage ramdisk (`init_boot`) remain untouched; TWRP is delivered exclusively inside `vendor_boot` (`67,108,864` bytes).
* **Storage & Virtual A/B:** `super` (`4,294,967,296` bytes, group `main` = `4,290,772,992` bytes) holds 7 EROFS logical partitions: `system`, `system_ext`, `vendor`, `product`, `vendor_dlkm`, `odm_dlkm`, `system_dlkm`.
* **Userdata Encryption:** `/metadata` (F2FS) stores `metadata_encryption` keys; `/data` (F2FS `inlinecrypt`) uses `fileencryption=aes-256-xts:aes-256-cts:v2` mapped through `dm-default-key` at `/dev/block/mapper/userdata`.
* **Display, Backlight & Touch:** CO5300 `466×466` round MIPI-DSI OLED (`panel-co5300-466x466-oled-cmd.ko`, `BGRA_8888` / `DRM_FORMAT_ARGB8888`), `/sys/class/leds/lcd-backlight/brightness` (`0–255`, default `140`), Hynitron `hyn,92xx` capacitive touch (`linkbus.ko` + `hynitron.ko` depending on `wiite_info` and `mtk_disp_notify`).
* **Reboot-Mode Hardware:** `toprgu@10007000/reboot-mode` (`syscon-reboot-mode`) writes `mode-recovery = 0x02` and `mode-bootloader = 0x03`, enabling button-free recovery and fastboot transitions.

---

## 2. `vendor_boot` v4 Dual-Fragment Design

`vendor_boot` v4 carries two legacy-LZ4 (`0x184c2102`) CPIO ramdisk fragments plus the VP69 V1.2 MT6768 DTB (`148,732` bytes) and a valid AVB 2.0 SHA-256 hash footer:

1. **Fragment 0 (`type=1`, `name=""` — Platform Ramdisk):** Preserves all 150 byte-exact stock V1.2 `.ko` modules (unstripped via `BOARD_DO_NOT_STRIP_VENDOR_RAMDISK_MODULES := true`), `first_stage_ramdisk/fstab.mt6768`, and exact `modules.load` (138), `modules.load.recovery` (144), `modules.dep`, `modules.softdep`, and `modules.alias`.
2. **Fragment 1 (`type=2`, `name="recovery"` — TWRP 14.1 Ramdisk):** Houses TWRP `recovery`, `servicemanager`, `keystore2`, isolated Android 15 crypto/boot/health HALs, `linkbus.ko` + `hynitron.ko`, VINTF manifests, and scalable `watch_mdpi` round UI.

---

## 3. Android 15 Cryptographic Isolation & Upstream Fixes

* **Isolated Linker Namespace (`/system/etc/ld.config.txt`):** `android.hardware.security.keymint-service` and `android.hardware.gatekeeper.libSoftGatekeeper` run inside an isolated `[crypto]` namespace searching `/system/lib64/mt6768/vendor` with a controlled link to `[system]` (`/system/lib64/mt6768/system:/system/lib64`) for `libbinder_ndk.so`, `liblog.so`, `libvndksupport.so`, and Bionic.
* **KeyMint Version Binding (`keymint.prop`):** `BOARD_RECOVERY_IMAGE_PREPARE` sets `ro.build.version.release=15`, `ro.build.version.security_patch=2026-08-05`, and `ro.vendor.build.security_patch=2026-08-05` in recovery's `prop.default`.
* **`system/vold` Patch (`patches/0001-system-vold-gatekeeper-v1-aidl.patch`):**
  1. Replaces legacy HIDL `gatekeeper@1.0` in `Decrypt.cpp` with the Android 15 **Gatekeeper V1 AIDL** (`android.hardware.gatekeeper.IGatekeeper/default`) + `IKeystoreAuthorization::addAuthToken()` contract for PIN/pattern/password unlock.
  2. Skips the `/data/data` → `/data/user/0` bind mount in `FsCrypt.cpp` inside recovery so `Data` backups do not duplicate app data and `Data` restores succeed cleanly.
* **`bootable/recovery` Patch (`patches/0002-bootable-recovery-twrp14-1-fixes.patch`):**
  1. Aligns `libtar` with `system/vold/fscrypt_policy.h` (`struct fscrypt_policy_v2`), updates `-ndk_platform` → `-ndk`, and adds `libasync_safe`, `libboot_control_client`, and `libsysutils`.
  2. Replaces removed Android 14 FDE `cryptfs_*` calls in `partitionmanager.cpp` / `partition.cpp` (using `DeviceMapper::Instance().DeleteDeviceIfExists("userdata")` via `libdm`).
  3. Fixes `minuitwrp/events.cpp` so `ABS_MT_TOUCH_MAJOR 0` / `ABS_MT_PRESSURE 0` never clobber an `ABS_MT_TRACKING_ID -1` touch release.
  4. Routes `vold` `LOG()` messages to `/tmp/recovery.log` via `StderrLogger` in `twrp.cpp`.
* **`SYST` Binder Alignment & Recovery-Only SELinux:** Both `vendor.boot-default` and `vendor.health-default` prepend `/system/lib64/mt6768/system` in `LD_LIBRARY_PATH` so all Binder traffic matches `servicemanager`'s `SYST` (`0x53595354`) header, `/system/bin/bootstrap/linker64 -> /system/bin/linker64` satisfies `servicemanager`'s `PT_INTERP`, and `sepolicy/recovery.te` marks `recovery` and `init` permissive only inside recovery.

---

## 4. Verification Gates (`verify_vendor_boot.py` & `generate_vbmeta_for_twrp.py`)

Every built `vendor_boot.img` is verified against 7 automated gates:
1. `vendor_boot` v4 header (byte-exact against stock V1.2), load addresses, cmdline, fragment table, VP69 DTB, and AVB `sha256` footer.
2. Platform fragment (`vendor_ramdisk00`): legacy LZ4, `fstab.mt6768`, 150 `.ko` modules, `modules.load`, `modules.load.recovery`, `modules.dep`, `modules.softdep`, `modules.alias`.
3. Recovery fragment (`vendor_ramdisk01`): legacy LZ4, overlay files including `linkbus.ko` + `hynitron.ko`, `recovery.fstab`, and `/system/bin/bootstrap/linker64`.
4. Three unique KeyMint properties in `prop.default`.
5. VINTF manifests, 6 device fragments, `keystore2` fragment, and service declarations/start requests.
6. `libminuitwrp.so` DRM + `DRM_FORMAT_ARGB8888` (`BGRA_8888`) markers and scalable `watch_mdpi` XML.
7. Full transitive ELF `DT_NEEDED` closure across all 52 `/system/bin/*` ELFs (`0` missing libraries).
