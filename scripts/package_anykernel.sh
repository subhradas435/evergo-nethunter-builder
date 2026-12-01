#!/usr/bin/env bash
set -euo pipefail

WORKSPACE="${1:?workspace required}"
OUT_DIR="${2:?out_dir required}"
MOD_OUT="${3:?modules_out_dir required}"
DIST_DIR="${4:?dist_dir required}"

AK3_DIR="${WORKSPACE}/AnyKernel3_work"
rm -rf "${AK3_DIR}"
git clone --depth=1 https://github.com/osm0sis/AnyKernel3.git "${AK3_DIR}"

rm -rf "${AK3_DIR}/.git" "${AK3_DIR}/README.md" "${AK3_DIR}/ramdisk" "${AK3_DIR}/modules"
cp "${WORKSPACE}/anykernel/anykernel.sh" "${AK3_DIR}/anykernel.sh"
chmod 755 "${AK3_DIR}/anykernel.sh"

BOOT_DIR="${OUT_DIR}/arch/arm64/boot"
if [ -f "${BOOT_DIR}/Image.gz-dtb" ]; then
  cp "${BOOT_DIR}/Image.gz-dtb" "${AK3_DIR}/"
elif [ -f "${BOOT_DIR}/Image.gz" ]; then
  cp "${BOOT_DIR}/Image.gz" "${AK3_DIR}/"
  if [ -f "${BOOT_DIR}/dts/mediatek/evergo.dtb" ]; then
    cp "${BOOT_DIR}/dts/mediatek/evergo.dtb" "${AK3_DIR}/dtb"
  fi
else
  echo "::error::No kernel Image.gz-dtb or Image.gz found in ${BOOT_DIR}"
  exit 1
fi

mkdir -p "${AK3_DIR}/rtl_modules"
cp -f "${MOD_OUT}"/*.ko "${AK3_DIR}/rtl_modules/"

mkdir -p "${DIST_DIR}"
DATE_TAG="$(date +%Y%m%d-%H%M)"
ZIP_NAME="NetHunter-evergo-4.14.186-RTL-AU-BU-${DATE_TAG}.zip"

cd "${AK3_DIR}"
zip -r9 "${DIST_DIR}/${ZIP_NAME}" . -x '*.git*'

echo "[+] AnyKernel3 zip created: ${DIST_DIR}/${ZIP_NAME}"
