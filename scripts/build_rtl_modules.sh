#!/usr/bin/env bash
set -euo pipefail

WORKSPACE="${1:?workspace required}"
KERNEL_SRC="${2:?kernel_src required}"
OUT_DIR="${3:?out_dir required}"
MOD_OUT="${4:?modules_out_dir required}"

export PATH="${WORKSPACE}/toolchains/clang-r383902/bin:${WORKSPACE}/toolchains/gcc64/bin:${WORKSPACE}/toolchains/gcc32/bin:${PATH}"

mkdir -p "${WORKSPACE}/drivers_src" "${MOD_OUT}"

KVER="$(cat "${OUT_DIR}/include/config/kernel.release")"
echo "[*] Building RTL modules against kernel release: ${KVER}"
echo "[*] Kernel build directory (KSRC): ${OUT_DIR}"

COMMON_KCFLAGS="-DCONFIG_LITTLE_ENDIAN -DCONFIG_IOCTL_CFG80211 -DRTW_USE_CFG80211_STA_EVENT"
COMMON_KCFLAGS="${COMMON_KCFLAGS} -Wno-error -Wno-error=unknown-warning-option -Wno-unknown-warning-option"
COMMON_KCFLAGS="${COMMON_KCFLAGS} -Wno-sometimes-uninitialized -Wno-parentheses-equality"
COMMON_KCFLAGS="${COMMON_KCFLAGS} -Wno-constant-conversion -Wno-tautological-compare -Wno-misleading-indentation"
COMMON_KCFLAGS="${COMMON_KCFLAGS} -Wno-address-of-packed-member -Wno-implicit-fallthrough -Wno-enum-conversion"
COMMON_KCFLAGS="${COMMON_KCFLAGS} -Wno-incompatible-pointer-types-discards-qualifiers -Wno-unused-variable -Wno-unused-function"

patch_realtek_makefile() {
  local mf="$1"
  # Disable x86 desktop platform
  sed -i 's/^CONFIG_PLATFORM_I386_PC[[:space:]]*=.*/CONFIG_PLATFORM_I386_PC = n/' "${mf}"
  # Enable ARM64 platform if present in Makefile (avoid Android NDK hardcoded paths)
  if grep -q "^CONFIG_PLATFORM_ARM64[[:space:]]*=" "${mf}"; then
    sed -i 's/^CONFIG_PLATFORM_ARM64[[:space:]]*=.*/CONFIG_PLATFORM_ARM64 = y/' "${mf}"
  elif grep -q "^CONFIG_PLATFORM_ARM64_RPI[[:space:]]*=" "${mf}"; then
    sed -i 's/^CONFIG_PLATFORM_ARM64_RPI[[:space:]]*=.*/CONFIG_PLATFORM_ARM64_RPI = y/' "${mf}"
  fi
  # Ensure warnings don't become hard errors in Makefile
  sed -i 's/-Werror//g' "${mf}"
  # Strip unsupported GCC warning flags for AOSP Clang 11.0.1
  sed -i 's/-Wno-cast-function-type//g; s/-Wno-stringop-overread//g' "${mf}"
  # Prevent Clang 11.0.1 from aborting on GCC-only warning options
  printf '\nEXTRA_CFLAGS += -Wno-error=unknown-warning-option -Wno-unknown-warning-option\n' >> "${mf}"
}

build_one_driver() {
  local name="$1"
  local repo="$2"
  local branch="$3"
  local expected_glob="$4"
  local src_dir="${WORKSPACE}/drivers_src/${name}"

  echo "============================================================"
  echo "[*] Cloning ${name}: ${repo} (branch: ${branch})"
  echo "============================================================"
  rm -rf "${src_dir}"
  git clone --depth=1 -b "${branch}" "${repo}" "${src_dir}"

  cd "${src_dir}"
  patch_realtek_makefile "${src_dir}/Makefile"

  # Try standard Makefile invocation first; fallback to direct Kbuild M= invocation if Makefile forces incompatible flags
  if ! make -j"$(nproc)" \
    ARCH=arm64 \
    SUBARCH=arm64 \
    CC=clang \
    LD=ld.lld \
    AR=llvm-ar \
    NM=llvm-nm \
    OBJCOPY=llvm-objcopy \
    OBJDUMP=llvm-objdump \
    STRIP=llvm-strip \
    HOSTCC=clang \
    HOSTLD=ld.lld \
    CLANG_TRIPLE=aarch64-linux-gnu- \
    CROSS_COMPILE=aarch64-linux-android- \
    KSRC="${OUT_DIR}" \
    KVER="${KVER}" \
    KCFLAGS="${COMMON_KCFLAGS}" \
    modules; then
    echo "::warning::${name} top-level Makefile target failed, retrying with direct Kbuild M=${src_dir}..."
    make -j"$(nproc)" \
      -C "${OUT_DIR}" \
      M="${src_dir}" \
      ARCH=arm64 \
      SUBARCH=arm64 \
      CC=clang \
      LD=ld.lld \
      AR=llvm-ar \
      NM=llvm-nm \
      OBJCOPY=llvm-objcopy \
      OBJDUMP=llvm-objdump \
      STRIP=llvm-strip \
      HOSTCC=clang \
      HOSTLD=ld.lld \
      CLANG_TRIPLE=aarch64-linux-gnu- \
      CROSS_COMPILE=aarch64-linux-android- \
      KCFLAGS="${COMMON_KCFLAGS}" \
      modules
  fi

  local ko_file
  ko_file="$(find "${src_dir}" -maxdepth 2 -name "*.ko" | head -n 1 || true)"
  if [ -z "${ko_file}" ] || [ ! -f "${ko_file}" ]; then
    echo "::error::Failed to produce .ko module for ${name}!"
    exit 1
  fi

  # Strip DWARF debug info (CONFIG_DEBUG_INFO=y makes unstripped .ko >30MB) while keeping symbol table for insmod
  llvm-strip --strip-debug "${ko_file}"
  cp "${ko_file}" "${MOD_OUT}/"
  local dest_ko="${MOD_OUT}/$(basename "${ko_file}")"
  echo "[+] Built and stripped: ${dest_ko}"
  modinfo "${dest_ko}" | grep -E "^(filename|version|license|depends|vermagic):" || true
}

build_one_driver "rtl8812au" "${AU_DRIVER_REPO}" "${AU_DRIVER_BRANCH}" "*88*au*.ko"
build_one_driver "rtl88x2bu" "${BU_DRIVER_REPO}" "${BU_DRIVER_BRANCH}" "*88*bu*.ko"

echo "[+] All RTL modules built successfully:"
ls -lh "${MOD_OUT}"
