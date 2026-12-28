#!/bin/bash
#=============================================================
# openwrt-6.18 DIY part 2
# 在官方 OpenWrt 源码根目录执行，feeds 更新并安装之后
#=============================================================

set -e

# 去掉与第三方源冲突的官方 feed 包（用我们 clone 的版本）
rm -rf ./feeds/packages/net/mosdns
rm -rf ./feeds/packages/net/v2ray-geodata
rm -rf ./feeds/luci/applications/luci-app-mosdns

# diy-ziyong 里不需要的组件（smartdns 未选用）
rm -rf ./package/diy-ziyong/smartdns

# 默认主题 argon 由 files/etc/uci-defaults/99-custom-settings 在首次开机时设置
# （luci-theme-bootstrap 自带 30_luci-theme-bootstrap 会把默认主题设回 bootstrap，
#  99-custom-settings 执行顺序靠后，会覆盖它）
# uci-defaults 脚本必须可执行（经 GitHub API 推送的文件默认无执行位，这里补上）
chmod +x ./files/etc/uci-defaults/99-custom-settings

# 去掉 luci-light 对 luci-theme-bootstrap 的硬依赖（我们不用 bootstrap/material 主题）
sed -i '/+luci-theme-bootstrap/d' ./feeds/luci/collections/luci-light/Makefile

# 去掉"系统"菜单下的"插件"入口（luci-mod-system 的 admin/system/plugins）
# 结束符只认一层缩进 /^\t},/，写宽了会先命中 action 子块闭合行、删半截毁掉整个 JSON
sed -i '/"admin\/system\/plugins": {/,/^\t},/d' ./feeds/luci/modules/luci-mod-system/root/usr/share/luci/menu.d/luci-mod-system.json
rm -f ./feeds/luci/modules/luci-mod-system/htdocs/luci-static/resources/view/system/plugins.js

# 修复 tar-1.35 与 libacl 2.4.0 的符号冲突（上游 openwrt/packages PR #30837 同款补丁）
# libacl 2.4.0 在 sys/acl.h 新增 acl_get_file_at 等 at 变体声明，与 tar 内部同名
# 静态函数（src/xattrs.c）冲突，编译 tar 时报错；补丁把 tar 内部函数改名 tar_acl_*
# 注意：补丁正文必须带 diff 文件头（--- a/src/xattrs.c / +++ b/src/xattrs.c），
# 2026-10-21 run 39608536547 曾因只有 hunks 无文件头，patch 报 "Only garbage was found
# in the patch input." 而编译失败。另外若 feed 快照已含上游补丁则跳过，避免双重应用。
if ls ./feeds/packages/utils/tar/patches/ 2>/dev/null | grep -qi 'acl' \
    || grep -rl 'tar_acl_get_file_at' ./feeds/packages/utils/tar/ >/dev/null 2>&1; then
  echo "tar acl fix already present in feed, skip patch"
else
  cat > ./feeds/packages/utils/tar/patches/001-avoid-acl_-prefix-for-functions.patch <<'TAR_ACL_PATCH'
From abd4560c18f26296c666597ae9e8a4a44031ae5f Mon Sep 17 00:00:00 2001
From: Pavel Cahyna <pcahyna@redhat.com>
Date: Wed, 24 Jun 2026 18:45:30 +0200
Subject: [PATCH] Avoid acl_ prefix for functions

The acl.h header from libacl uses acl_ prefix for its functions. Avoid
defining functions with the same name in order to protect its namespace.

(cherry picked from commit 08c3fc2e9337094aff01a511170fd35fdb8f1ee3,
adjusted to the tar 1.35 call sites)
Signed-off-by: Daniel Golle <daniel@makrotopia.org>
---
 src/xattrs.c | 30 +++++++++++++++---------------
 1 file changed, 15 insertions(+), 15 deletions(-)

--- a/src/xattrs.c
+++ b/src/xattrs.c
@@ -139,13 +139,13 @@ static struct
 #ifdef HAVE_POSIX_ACLS
 
 /* acl-at wrappers, TODO: move to gnulib in future? */
-static acl_t acl_get_file_at (int, const char *, acl_type_t);
-static int acl_set_file_at (int, const char *, acl_type_t, acl_t);
+static acl_t tar_acl_get_file_at (int, const char *, acl_type_t);
+static int tar_acl_set_file_at (int, const char *, acl_type_t, acl_t);
 static int file_has_acl_at (int, char const *, struct stat const *);
-static int acl_delete_def_file_at (int, char const *);
+static int tar_acl_delete_def_file_at (int, char const *);
 
-/* acl_get_file_at */
-#define AT_FUNC_NAME acl_get_file_at
+/* tar_acl_get_file_at */
+#define AT_FUNC_NAME tar_acl_get_file_at
 #define AT_FUNC_RESULT acl_t
 #define AT_FUNC_FAIL (acl_t)NULL
 #define AT_FUNC_F1 acl_get_file
@@ -159,8 +159,8 @@ static int acl_delete_def_file_at (int,
 #undef AT_FUNC_POST_FILE_PARAM_DECLS
 #undef AT_FUNC_POST_FILE_ARGS
 
-/* acl_set_file_at */
-#define AT_FUNC_NAME acl_set_file_at
+/* tar_acl_set_file_at */
+#define AT_FUNC_NAME tar_acl_set_file_at
 #define AT_FUNC_F1 acl_set_file
 #define AT_FUNC_POST_FILE_PARAM_DECLS   , acl_type_t type, acl_t acl
 #define AT_FUNC_POST_FILE_ARGS          , type, acl
@@ -170,8 +170,8 @@ static int acl_delete_def_file_at (int,
 #undef AT_FUNC_POST_FILE_PARAM_DECLS
 #undef AT_FUNC_POST_FILE_ARGS
 
-/* acl_delete_def_file_at */
-#define AT_FUNC_NAME acl_delete_def_file_at
+/* tar_acl_delete_def_file_at */
+#define AT_FUNC_NAME tar_acl_delete_def_file_at
 #define AT_FUNC_F1 acl_delete_def_file
 #define AT_FUNC_POST_FILE_PARAM_DECLS
 #define AT_FUNC_POST_FILE_ARGS
@@ -299,10 +299,10 @@ xattrs__acls_set (struct tar_stat_info c
       /* No "default" IEEE 1003.1e ACL set for directory.  At this moment,
          FILE_NAME may already have inherited default acls from parent
          directory;  clean them up. */
-      if (acl_delete_def_file_at (chdir_fd, file_name))
+      if (tar_acl_delete_def_file_at (chdir_fd, file_name))
         WARNOPT (WARN_XATTR_WRITE,
                 (0, errno,
-                 _("acl_delete_def_file_at: Cannot drop default POSIX ACLs "
+                 _("tar_acl_delete_def_file_at: Cannot drop default POSIX ACLs "
                    "for file '%s'"),
                  file_name));
       return;
@@ -316,11 +316,11 @@ xattrs__acls_set (struct tar_stat_info c
       return;
     }
 
-  if (acl_set_file_at (chdir_fd, file_name, type, acl) == -1)
+  if (tar_acl_set_file_at (chdir_fd, file_name, type, acl) == -1)
     /* warn even if filesystem does not support acls */
     WARNOPT (WARN_XATTR_WRITE,
 	     (0, errno,
-	      _ ("acl_set_file_at: Cannot set POSIX ACLs for file '%s'"),
+	      _ ("tar_acl_set_file_at: Cannot set POSIX ACLs for file '%s'"),
 	      file_name));
 
   acl_free (acl);
@@ -357,10 +357,10 @@ acls_get_text (int parentfd, const char
   char *val = NULL;
   acl_t acl;
 
-  if (!(acl = acl_get_file_at (parentfd, file_name, type)))
+  if (!(acl = tar_acl_get_file_at (parentfd, file_name, type)))
     {
       if (errno != ENOTSUP)
-        call_arg_warn ("acl_get_file_at", file_name);
+        call_arg_warn ("tar_acl_get_file_at", file_name);
       return;
     }
 
TAR_ACL_PATCH
fi

# simple-obfs 源码包哈希修正（helloworld package/ssr）
# fw876/helloworld@cdf326ee 把 PKG_SOURCE 切回 tar.xz 并记录哈希 7a0154d2…，
# 但该哈希是其 CI 的旧版 download.mk 打包产物；官方 main 现用 rawgit
#（git archive + tar --mode=a-s --sort=name + xz -7e）重新打包后哈希为 da5af052…。
# 源码本身仍是上游 shadowsocks/simple-obfs@486bebd（含 pinned 子模块 libcork），内容无变化，
# 只是 tarball 打包格式差异导致校验失败（run 39656499052 实测 got 值）。
sed -i 's/^PKG_MIRROR_HASH:=7a0154d2de18373e52783d1b64cf5204471049c2d2c64f0b3323d7f430aa4275$/PKG_MIRROR_HASH:=da5af052265fbfba7a11ee4195257f9bc13f44d054d8fdcbace0639360870035/' ./package/ssr/simple-obfs/Makefile
grep -q '^PKG_MIRROR_HASH:=da5af052265fbfba7a11ee4195257f9bc13f44d054d8fdcbace0639360870035$' ./package/ssr/simple-obfs/Makefile || { echo "ERROR: simple-obfs 哈希修补失败"; exit 1; }

# luci-app-ssr-plus 的 3proxy 依赖去除（helloworld package/ssr）
# helloworld dev 分支的 luci-app-ssr-plus（v198.5 起）把 3proxy 挂在
# INCLUDE_Http_Proxy 的条件依赖上，而 Http Proxy 在 x86_64 默认开（default y），
# 但 3proxy 不在任何 feed 里（官方 packages feed 已移除），apk 装包时报
# "3proxy (no such package)"，导致 package/install 失败（run 45092944077 实测）。
# 用户实际只用 nikki，ssr-plus 的 Http Proxy 功能用不上，直接去掉这行依赖；
# 若上游恢复提供 3proxy，可删掉本段。
sed -i '/+PACKAGE_\$(PKG_NAME)_INCLUDE_Http_Proxy:3proxy/d' ./package/ssr/luci-app-ssr-plus/Makefile
grep -q '3proxy' ./package/ssr/luci-app-ssr-plus/Makefile && { echo "ERROR: 3proxy 依赖去除失败"; exit 1; }

# Rust 工具链上游迁移适配（helloworld / openwrt-passwall-packages）
# openwrt/packages 2026-12-16（3a9f8b5d42）删除 lang/rust，rust 工具链移入
# openwrt 核心：include/rust-package.mk + tools/rust + libstd-rust，
# USE_RUST_TOOLCHAIN 默认开（prebuilt）。第三方包仍 include 旧路径
# feeds/packages/lang/rust/rust-package.mk 并无条件依赖 rust/host，
# 编译 smartdns 时直接报该文件不存在（run 50708818527 实测，
# shadowsocks-rust 同因）。逐个改到核心路径：
# - include 改 $(INCLUDE_DIR)/rust-package.mk（核心版自带
#   PKG_BUILD_DEPENDS += USE_RUST_TOOLCHAIN:libstd-rust 条件依赖，
#   故删掉旧的无条件 rust/host 行）
# - 核心版 cargo 默认 --offline（要求 vendor tarball），第三方包没有，
#   去掉 --offline 恢复旧行为（编译时在线拉 crates，Actions 有网）
# - DEPENDS 的 RUST_ARCH_DEPENDS 换 RUST_PKG_DEPENDS（多带
#   +RUST_PREFER_DYNAMIC:libstd-rust 运行时依赖，默认动态链接 libstd）；
#   shadow-tls/tuic-client 的 DEPENDS 只有架构约束，手动补同一依赖
for mk in $(grep -rl 'feeds/packages/lang/rust/rust-package.mk' package --include=Makefile); do
  echo "rust migration fix: $mk"
  sed -i -E \
    -e 's#include \$\(TOPDIR\)/feeds/packages/lang/rust/rust-package\.mk#include $(INCLUDE_DIR)/rust-package.mk\nCARGO_PKG_ARGS:=$(filter-out --offline,$(CARGO_PKG_ARGS))#' \
    -e '/^PKG_BUILD_DEPENDS:=rust\/host$/d' \
    -e '/^PKG_BUILD_DEPENDS:=PACKAGE_smartdns-ui:rust\/host$/d' \
    -e 's/RUST_ARCH_DEPENDS/RUST_PKG_DEPENDS/g' \
    -e 's/^([[:space:]]*DEPENDS:=@\([^)]*\))$/\1 +RUST_PREFER_DYNAMIC:libstd-rust/' \
    "$mk"
done
if grep -rl 'feeds/packages/lang/rust/rust-package.mk' package --include=Makefile | grep -q .; then
  echo "ERROR: 仍有 Makefile 引用旧 rust-package.mk 路径"; exit 1
fi
if grep -rE '^PKG_BUILD_DEPENDS:=.*rust/host' package --include=Makefile | grep -q .; then
  echo "ERROR: 仍有 Makefile 无条件依赖 rust/host"; exit 1
fi

# helloworld 等已自行适配核心路径（RUST_MK_DIR 条件 include），旧路径 grep 匹配不到，
# 上面整段迁移修补都会被跳过，两个坑先后实测：
# - --offline 没被去掉，cargo 离线拉不到 crates（run 52191508312 shadowsocks-rust：
#   error: no matching package named 'aes' found）
# - DEPENDS 仍是 RUST_ARCH_DEPENDS（只有架构约束），核心版默认动态链接 libstd，
#   缺 +RUST_PREFER_DYNAMIC:libstd-rust 运行时依赖，打包时报
#   "Package shadowsocks-rust-sslocal is missing dependencies for libstd-<hash>.so"
#   （run 52210893861 实测）；shadow-tls/tuic-client 的 DEPENDS 只有架构约束，
#   同样缺这行。ipt2socks-rs/dns2socks-rust/smartdns-ui 同理。
# 通用兜底：凡 include rust-package.mk 的 Makefile，一律补齐三项（幂等，
# 旧路径已修过的重跑无副作用）：去 --offline、RUST_ARCH_DEPENDS 换
# RUST_PKG_DEPENDS、纯架构约束的 DEPENDS 补 libstd-rust 运行时依赖。
for mk in $(grep -rlE '^include .*rust-package\.mk$' package --include=Makefile); do
  echo "rust generic fix: $mk"
  sed -i -E \
    -e 's/RUST_ARCH_DEPENDS/RUST_PKG_DEPENDS/g' \
    -e 's/^([[:space:]]*DEPENDS:=@\([^)]*\))$/\1 +RUST_PREFER_DYNAMIC:libstd-rust/' \
    "$mk"
  grep -q 'filter-out --offline' "$mk" || \
    sed -i -E '/^include .*rust-package\.mk$/a CARGO_PKG_ARGS:=$(filter-out --offline,$(CARGO_PKG_ARGS))' "$mk"
done
for mk in $(grep -rlE '^include .*rust-package\.mk$' package --include=Makefile); do
  grep -q 'filter-out --offline' "$mk" || { echo "ERROR: $mk 未去掉 cargo --offline"; exit 1; }
  grep -q 'RUST_ARCH_DEPENDS' "$mk" && { echo "ERROR: $mk 仍用 RUST_ARCH_DEPENDS，缺 libstd-rust 运行时依赖"; exit 1; }
  grep -qE 'RUST_PKG_DEPENDS|RUST_PREFER_DYNAMIC:libstd-rust' "$mk" || { echo "ERROR: $mk 缺 libstd-rust 运行时依赖"; exit 1; }
done

echo "DIY part 2 done"
