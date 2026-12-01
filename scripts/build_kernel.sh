#!/usr/bin/env bash
set -euo pipefail

WORKSPACE="${1:?workspace required}"
KERNEL_SRC="${2:?kernel_src required}"
OUT_DIR="${3:?out_dir required}"

export PATH="${WORKSPACE}/toolchains/clang-r383902/bin:${WORKSPACE}/toolchains/gcc64/bin:${WORKSPACE}/toolchains/gcc32/bin:${PATH}"

mkdir -p "${OUT_DIR}"

MAKE_ARGS=(
  "O=${OUT_DIR}"
  "ARCH=arm64"
  "SUBARCH=arm64"
  "CC=clang"
  "LD=ld.lld"
  "AR=llvm-ar"
  "NM=llvm-nm"
  "OBJCOPY=llvm-objcopy"
  "OBJDUMP=llvm-objdump"
  "STRIP=llvm-strip"
  "HOSTCC=clang"
  "HOSTLD=ld.lld"
  "CLANG_TRIPLE=aarch64-linux-gnu-"
  "CROSS_COMPILE=aarch64-linux-android-"
  "CROSS_COMPILE_ARM32=arm-linux-androideabi-"
)

cd "${KERNEL_SRC}"

BASE_DEFCONFIG=""
if [ -f "${WORKSPACE}/configs/stock_defconfig" ]; then
  echo "[*] Using extracted stock_defconfig from repo configs/"
  cp "${WORKSPACE}/configs/stock_defconfig" "${KERNEL_SRC}/arch/arm64/configs/evergo_stock_defconfig"
  BASE_DEFCONFIG="evergo_stock_defconfig"
else
  echo "::warning::configs/stock_defconfig not found; searching kernel_src/arch/arm64/configs/..."
  for candidate in evergo_defconfig evergo-perf_defconfig everpal_defconfig mt6833_defconfig; do
    if [ -f "${KERNEL_SRC}/arch/arm64/configs/${candidate}" ]; then
      BASE_DEFCONFIG="${candidate}"
      break
    fi
  done
  if [ -z "${BASE_DEFCONFIG}" ]; then
    echo "::error::No base defconfig found! Copy Desktop/stock_defconfig to configs/stock_defconfig."
    exit 1
  fi
fi

echo "[*] Merging ${BASE_DEFCONFIG} + nethunter_evergo.config..."
ARCH=arm64 scripts/kconfig/merge_config.sh -m -O "${OUT_DIR}" \
  "arch/arm64/configs/${BASE_DEFCONFIG}" \
  "${WORKSPACE}/configs/nethunter_evergo.config"

if [ "${DISABLE_CFI:-false}" = "true" ]; then
  echo "[*] Disabling Clang CFI completely per workflow input..."
  scripts/config --file "${OUT_DIR}/.config" \
    --disable CONFIG_CFI_CLANG \
    --disable CONFIG_CFI_CLANG_SHADOW \
    --disable CONFIG_CFI_PERMISSIVE \
    --disable CONFIG_CFI
fi

# --- Handle MICROTRUST_TEE_VERSION (e.g. "400" vs "300") ---
TEE_OVERRIDE="${NH_MICROTRUST_TEE_VERSION:-auto}"
if [ "${TEE_OVERRIDE}" != "auto" ]; then
  echo "[*] Forcing CONFIG_MICROTRUST_TEE_VERSION=\"${TEE_OVERRIDE}\""
  scripts/config --file "${OUT_DIR}/.config" --set-str MICROTRUST_TEE_VERSION "${TEE_OVERRIDE}"
else
  CUR_TEE_VER="$(sed -n 's/^CONFIG_MICROTRUST_TEE_VERSION="\(.*\)"/\1/p' "${OUT_DIR}/.config" | head -n 1 || true)"
  if [ -n "${CUR_TEE_VER}" ]; then
    if [ -d "${KERNEL_SRC}/drivers/tee/teei/${CUR_TEE_VER}" ] || [ -d "${KERNEL_SRC}/drivers/misc/mediatek/teei/${CUR_TEE_VER}" ]; then
      echo "[*] Verified TEEI directory exists for CONFIG_MICROTRUST_TEE_VERSION=\"${CUR_TEE_VER}\""
    else
      NEW_TEE_VER=""
      for candidate_ver in 300 400 280 251; do
        if [ -d "${KERNEL_SRC}/drivers/tee/teei/${candidate_ver}" ] || [ -d "${KERNEL_SRC}/drivers/misc/mediatek/teei/${candidate_ver}" ]; then
          NEW_TEE_VER="${candidate_ver}"
          break
        fi
      done
      if [ -n "${NEW_TEE_VER}" ]; then
        echo "::warning::teei/${CUR_TEE_VER} not found in kernel_src; switching CONFIG_MICROTRUST_TEE_VERSION to \"${NEW_TEE_VER}\""
        scripts/config --file "${OUT_DIR}/.config" --set-str MICROTRUST_TEE_VERSION "${NEW_TEE_VER}"
      else
        echo "::warning::No matching teei/<ver> dir found in kernel_src; leaving CONFIG_MICROTRUST_TEE_VERSION=\"${CUR_TEE_VER}\""
      fi
    fi
  fi
fi

# --- Handle MTK_GPU_VERSION (e.g. "mali valhall r32p1" vs "") ---
GPU_OVERRIDE="${NH_MTK_GPU_VERSION:-auto}"
if [ "${GPU_OVERRIDE}" != "auto" ]; then
  # Allow passing literal "" or "empty" to clear CONFIG_MTK_GPU_VERSION
  if [ "${GPU_OVERRIDE}" = "empty" ] || [ "${GPU_OVERRIDE}" = '""' ]; then
    GPU_OVERRIDE=""
  fi
  echo "[*] Forcing CONFIG_MTK_GPU_VERSION=\"${GPU_OVERRIDE}\""
  scripts/config --file "${OUT_DIR}/.config" --set-str MTK_GPU_VERSION "${GPU_OVERRIDE}"
else
  CUR_GPU_VER="$(sed -n 's/^CONFIG_MTK_GPU_VERSION="\(.*\)"/\1/p' "${OUT_DIR}/.config" | head -n 1 || true)"
  if [ -n "${CUR_GPU_VER}" ]; then
    read -r gpu_w1 gpu_w2 gpu_w3 _ <<< "${CUR_GPU_VER}"
    GPU_PATH_FOUND=false
    if [ -n "${gpu_w1:-}" ] && [ -n "${gpu_w2:-}" ] && [ -n "${gpu_w3:-}" ]; then
      if [ -d "${KERNEL_SRC}/drivers/misc/mediatek/gpu/gpu_${gpu_w1}/${gpu_w1}_${gpu_w2}/${gpu_w1}-${gpu_w3}" ] || \
         find "${KERNEL_SRC}/drivers/misc/mediatek/gpu" -maxdepth 4 -type d -name "*${gpu_w3}*" 2>/dev/null | grep -q .; then
        GPU_PATH_FOUND=true
      fi
    fi
    if [ "${GPU_PATH_FOUND}" = "true" ]; then
      echo "[*] Verified GPU DDK path exists for CONFIG_MTK_GPU_VERSION=\"${CUR_GPU_VER}\""
    else
      REPO_GPU_VER=""
      for cfg in "${KERNEL_SRC}"/arch/arm64/configs/*evergo* "${KERNEL_SRC}"/arch/arm64/configs/*mt6833* "${KERNEL_SRC}"/arch/arm64/configs/*everpal*; do
        if [ -f "${cfg}" ]; then
          REPO_GPU_VER="$(sed -n 's/^CONFIG_MTK_GPU_VERSION="\(.*\)"/\1/p' "${cfg}" | head -n 1 || true)"
          [ -n "${REPO_GPU_VER}" ] && break
        fi
      done
      echo "::warning::GPU DDK for CONFIG_MTK_GPU_VERSION=\"${CUR_GPU_VER}\" not found in kernel_src; setting CONFIG_MTK_GPU_VERSION=\"${REPO_GPU_VER}\""
      scripts/config --file "${OUT_DIR}/.config" --set-str MTK_GPU_VERSION "${REPO_GPU_VER}"
    fi
  fi
fi

echo "[*] Running olddefconfig..."
make "${MAKE_ARGS[@]}" olddefconfig

echo "[*] Key NetHunter & MediaTek Kconfig verification:"
grep -E "^(CONFIG_LOCALVERSION|CONFIG_MICROTRUST_TEE_VERSION|CONFIG_MTK_GPU_VERSION|CONFIG_MAC80211|CONFIG_CFG80211_WEXT|CONFIG_RFKILL|CONFIG_SYSVIPC|CONFIG_USB_CONFIGFS_F_HID|CONFIG_MODULES|CONFIG_MODVERSIONS|CONFIG_CFI)" "${OUT_DIR}/.config" || true

JOBS="$(nproc)"
echo "[*] Compiling kernel + modules with -j${JOBS}..."
if grep -q "^CONFIG_BUILD_ARM64_APPENDED_DTB_IMAGE=y" "${OUT_DIR}/.config"; then
  make -j"${JOBS}" "${MAKE_ARGS[@]}" Image.gz-dtb modules
else
  make -j"${JOBS}" "${MAKE_ARGS[@]}" Image.gz dtbs modules
fi

KREL="$(cat "${OUT_DIR}/include/config/kernel.release" 2>/dev/null || echo unknown)"
echo "[+] Kernel build finished! Kernel release: ${KREL}"
ls -lh "${OUT_DIR}/arch/arm64/boot/"
