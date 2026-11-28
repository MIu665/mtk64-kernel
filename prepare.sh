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

echo "== 6b) 关闭本机不需要/不存在的功能：相机、闪光灯、SIM 检测、LCT devinfo =="
# 相机（驱动与传感器都关，避免引用未定义符号）
sed -i 's/^CONFIG_MTK_IMGSENSOR=y/# CONFIG_MTK_IMGSENSOR is not set/' "$DC"
sed -i 's/^CONFIG_LCT_CAMERA_KERNEL=y/# CONFIG_LCT_CAMERA_KERNEL is not set/' "$DC"
sed -i 's|^CONFIG_CUSTOM_KERNEL_IMGSENSOR=.*|CONFIG_CUSTOM_KERNEL_IMGSENSOR=""|' "$DC"
# 闪光灯
sed -i 's/^CONFIG_MTK_FLASHLIGHT=y/# CONFIG_MTK_FLASHLIGHT is not set/' "$DC"
sed -i 's|^CONFIG_CUSTOM_KERNEL_FLASHLIGHT=.*|CONFIG_CUSTOM_KERNEL_FLASHLIGHT=""|' "$DC"
# SIM 检测
sed -i 's/^CONFIG_LCT_SIM_CHECK=y/# CONFIG_LCT_SIM_CHECK is not set/' "$DC"
# LCT devinfo（会空指针崩溃）
sed -i 's/^CONFIG_LCT_DEVINFO_SUPPORT=y/# CONFIG_LCT_DEVINFO_SUPPORT is not set/' "$DC"
grep -E 'IMGSENSOR|FLASHLIGHT|LCT_SIM_CHECK|LCT_DEVINFO|LCT_CAMERA' "$DC"

echo "== 6d) 关闭本机不匹配的传感器与触摸驱动 =="
# 传感器（Moto 用博世 BMA253 / LTR778，本机不是这套）
sed -i 's/^CONFIG_CUSTOM_KERNEL_ACCELEROMETER=y/# CONFIG_CUSTOM_KERNEL_ACCELEROMETER is not set/' "$DC"
sed -i 's/^CONFIG_CUSTOM_KERNEL_ALSPS=y/# CONFIG_CUSTOM_KERNEL_ALSPS is not set/' "$DC"
sed -i 's/^CONFIG_LCT_MTK_BMA253_NEW=y/# CONFIG_LCT_MTK_BMA253_NEW is not set/' "$DC"
sed -i 's/^CONFIG_LCT_LTR778_NEW=y/# CONFIG_LCT_LTR778_NEW is not set/' "$DC"
# 触摸（Moto 用 GT917D / HX8527，本机是 ST16XX）
sed -i 's/^CONFIG_TOUCHSCREEN_MTK_LCT_HX8527=y/# CONFIG_TOUCHSCREEN_MTK_LCT_HX8527 is not set/' "$DC"
sed -i 's/^CONFIG_TOUCHSCREEN_MTK_LCT_GT917D=y/# CONFIG_TOUCHSCREEN_MTK_LCT_GT917D is not set/' "$DC"
grep -E 'ACCELEROMETER|ALSPS|BMA253|LTR778|HX8527|GT917D' "$DC"

echo "== 6c) 兜底：把 devinfo 记录函数改成空操作 =="
python3 - "$K/drivers/misc/mediatek/lct_devinfo/dev_info.c" <<'PYEOF'
import os, sys
p = sys.argv[1]
if not os.path.exists(p):
    print("dev_info.c not present, skip")
    sys.exit(0)
s = open(p, encoding="utf-8", errors="replace").read()
if "patched: devinfo no-op" in s:
    print("already patched")
    sys.exit(0)
old = "int devinfo_check_add_device(struct devinfo_struct *dev)\n{"
if old in s:
    s = s.replace(old, old + "\n\treturn 0; /* patched: devinfo no-op */", 1)
    open(p, "w", encoding="utf-8", newline="\n").write(s)
    print("devinfo_check_add_device -> no-op")
else:
    print("WARN: signature not found")
PYEOF

echo "== 7) 去掉 -Werror（老代码 + 新编译器会因 unused variable 中断）=="
grep -q 'KBUILD_CFLAGS += -Wno-error' "$K/Makefile" || echo 'KBUILD_CFLAGS += -Wno-error' >> "$K/Makefile"
find "$K" -name Makefile -exec sed -i '/ccflags-y/ s/[[:space:]]-Werror\([[:space:]]\|$\)/ /g' {} +

echo "== prepare 完成 =="
