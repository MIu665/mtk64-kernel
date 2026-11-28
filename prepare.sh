#!/usr/bin/env bash
# 把 ST7796 驱动挂进 MTK 3.18 内核树，并修掉已知的构建障碍。
# 用法: bash prepare.sh <kernel_dir>
set -e
K=${1:-kernel}
LCM="$K/drivers/misc/mediatek/lcm"
NAME=st7796_240x240_dsi_cmd
LCM_NAME=st7796_eqvga_dsi_cmd
GUARD=ST7796_240X240_DSI_CMD
DRV_SRC="$(cd "$(dirname "$0")" && pwd)/st7796_240x240_dsi_cmd.c"

echo "== 1) 放置驱动 =="
mkdir -p "$LCM/$NAME"
cp "$DRV_SRC" "$LCM/$NAME/$NAME.c"
cat > "$LCM/$NAME/Makefile" <<EOF
obj-y += $NAME.o

ccflags-\$(CONFIG_MTK_LCM) += -I\$(srctree)/drivers/misc/mediatek/lcm/inc
EOF

echo "== 2) 补 scripts/Makefile.include（该快照里被放到 tools/scripts 下）=="
if [ ! -f "$K/scripts/Makefile.include" ] && [ -f "$K/tools/scripts/Makefile.include" ]; then
  cp "$K/tools/scripts/Makefile.include" "$K/scripts/Makefile.include"
fi

echo "== 3) DrvGen 桩（ALPS 主机工具，公开树没有）=="
mkdir -p "$K/tools/dct"
cat > "$K/tools/dct/DrvGen.py" <<'EOF'
#!/bin/sh
mkdir -p "$2"
: > "$2/cust.dtsi"
echo "[DrvGen stub] $2/cust.dtsi"
EOF
chmod +x "$K/tools/dct/DrvGen.py"

echo "== 4) 老 dtc 在新 gcc 下的 yylloc 重复定义 =="
grep -q 'fcommon' "$K/scripts/dtc/Makefile" || echo 'HOSTCFLAGS += -fcommon' >> "$K/scripts/dtc/Makefile"

echo "== 5) 修改 mt65xx_lcm_list.c =="
python3 - "$LCM/mt65xx_lcm_list.c" "$NAME" "$GUARD" "$LCM_NAME" <<'PYEOF'
import sys
path, name, guard, lcm_name = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
src = open(path, encoding="utf-8", errors="replace").read()
if name in src:
    print("already patched")
    sys.exit(0)
lines = src.split("\n")
out, done_ext, done_drv, done_name, in_names = [], False, False, False, False
for line in lines:
    if not done_ext and line.startswith("LCM_DRIVER *lcm_driver_list[]"):
        out.append("extern LCM_DRIVER %s_lcm_drv;" % name)
        done_ext = True
    if done_ext and not done_drv and line.strip() == "};":
        out += ["#if defined(%s)" % guard, "\t&%s_lcm_drv," % name, "#endif"]
        done_drv = True
    if "lcm_name_list[][128]" in line:
        in_names = True
        out.append(line)
        continue
    if in_names and not done_name and line.strip() == "};":
        out += ["#if defined(%s)" % guard, '\t"%s",' % lcm_name, "#endif"]
        done_name = True
    out.append(line)
open(path, "w", encoding="utf-8", newline="\n").write("\n".join(out))
print("patched:", done_ext, done_drv, done_name)
PYEOF

echo "== 6) defconfig =="
DC="$K/arch/arm64/configs/nicklaus_defconfig"
grep -q '^CONFIG_MTK_LCM=y' "$DC" || printf '\nCONFIG_MTK_LCM=y\n' >> "$DC"
if grep -q '^CONFIG_CUSTOM_KERNEL_LCM=' "$DC"; then
  sed -i "s|^CONFIG_CUSTOM_KERNEL_LCM=.*|CONFIG_CUSTOM_KERNEL_LCM=\"$NAME\"|" "$DC"
else
  printf 'CONFIG_CUSTOM_KERNEL_LCM="%s"\n' "$NAME" >> "$DC"
fi
grep -E '^CONFIG_MTK_LCM|^CONFIG_CUSTOM_KERNEL_LCM' "$DC"

echo "== 6b) 关掉本机不存在的 Moto/LCT 专属功能 =="
for opt in CONFIG_LCT_DEVINFO_SUPPORT CONFIG_LCT_CABC_MODE_SUPPORT \
           CONFIG_LCT_HBM_SUPPORT CONFIG_LCT_CAPSENSOR_SUPPORT \
           CONFIG_LCT_CUSTOM_KERNEL_CAPSENSOR CONFIG_LCT_CAPSENSOR_SX9310 \
           CONFIG_LCT_FPS_ET320 CONFIG_LCT_SIM_CHECK CONFIG_LCT_RPMB_TRIGGER \
           CONFIG_LCT_CAMERA_KERNEL; do
  sed -i "s/^$opt=y/# $opt is not set/" "$DC"
done
grep -c 'is not set' "$DC"

echo "== 7) 去掉 -Werror（老代码 + 新编译器会因 unused variable 中断）=="
grep -q 'KBUILD_CFLAGS += -Wno-error' "$K/Makefile" || echo 'KBUILD_CFLAGS += -Wno-error' >> "$K/Makefile"
find "$K" -name Makefile -exec sed -i '/ccflags-y/ s/[[:space:]]-Werror\([[:space:]]\|$\)/ /g' {} +

echo "== prepare 完成 =="
