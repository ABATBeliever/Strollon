#!/usr/bin/env bash
set -e

# Strollon Linux aarch64 ビルドスクリプト
# Nuitka はクロスコンパイルできないため、実際に aarch64 環境（例: Raspberry Pi 4B 上の Ubuntu 24.04 LTS）で実行すること。

VERSION="${1:?バージョン番号を指定してください（例: 1.4.0.0）}"
ARCH="arm64"                                        # .deb / ディレクトリ名・ファイル名の表記（Debian慣習）
# RPM/AppImageは "aarch64" 表記を使う（Debianの "arm64" とは異なる点に注意）
RPM_ARCH="aarch64"
APPIMAGE_ARCH="aarch64"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APPDIR="$ROOT_DIR/Strollon.AppDir"
BIN_DEST="$APPDIR/usr/bin/Strollon"
APPIMAGETOOL="$SCRIPT_DIR/appimagetool-aarch64.AppImage"
APPIMAGETOOL_URL="https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-aarch64.AppImage"
NUITKA_OUTPUT="$ROOT_DIR/Strollon.bin"

APP_NAME="strollon"                                 # コマンド名・パッケージ名
BIN_NAME="Strollon"                                 # AppDir/usr/bin/Strollon と同じ
INSTALL_PREFIX="/opt/Strollon"                      # AppImageと同じ自己完結
MAINTAINER="ABATBeliever <abatbeliever@outlook.jp>" # 開発者表記
URL="https://abatbeliever.net"                      # 開発元
LICENSE="LGPL"                                      # ライセンス（RPM specのLicense:欄用の文字列）
DESCRIPTION="Strollon WebBrowser"

# ---------------------------------------------------------------------
# 出力ディレクトリ構成
# ---------------------------------------------------------------------
#   <ARCH>-bin/AppImage/  ... Strollon-arm64.AppImage 一式
#   <ARCH>-bin/deb/       ... .deb 一式
#   <ARCH>-bin/rpm/       ... .rpm 一式
#   <ARCH>-bin/tarball/   ... .tar.xz 一式
DIST_DIR="$ROOT_DIR/${ARCH}-bin"
DIST_APPIMAGE="$DIST_DIR/AppImage"
DIST_DEB="$DIST_DIR/deb"
DIST_RPM="$DIST_DIR/rpm"
DIST_TARBALL="$DIST_DIR/tarball"
mkdir -p "$DIST_APPIMAGE" "$DIST_DEB" "$DIST_RPM" "$DIST_TARBALL"

APPIMAGE_OUTPUT="$DIST_APPIMAGE/Strollon-${ARCH}.AppImage"

# 各出力ディレクトリに同梱するドキュメント
LICENSE_FILE="$ROOT_DIR/LICENSE"
RELEASE_NOTE_FILE="$ROOT_DIR/ReleaseNote.txt"
README_FILE="$ROOT_DIR/README.TXT"
for _doc in "$LICENSE_FILE" "$RELEASE_NOTE_FILE" "$README_FILE"; do
    if [ ! -f "$_doc" ]; then
        echo "[ERROR] 同梱予定のドキュメントが見つかりません: $_doc" >&2
        exit 1
    fi
done

# 各出力ディレクトリに LICENSE / ReleaseNote.txt / README.TXT をコピーする
copy_release_docs() {
    local dest="$1"
    cp "$LICENSE_FILE" "$dest/LICENSE"
    cp "$RELEASE_NOTE_FILE" "$dest/ReleaseNote.txt"
    cp "$README_FILE" "$dest/README.TXT"
}

echo "======================================================================"
echo "[INFO] Strollon Linux ビルド開始  (version=$VERSION, arch=$ARCH)"
echo "======================================================================"
echo "[INFO] SCRIPT_DIR : $SCRIPT_DIR"
echo "[INFO] ROOT_DIR   : $ROOT_DIR"
echo "[INFO] APPDIR     : $APPDIR"
echo "[INFO] 出力先     : $DIST_DIR/{AppImage,deb,rpm,tarball}/"

# ---------------------------------------------------------------------
# [1/5] AppImageTool の準備
# ---------------------------------------------------------------------
echo ""
echo "---- [1/5] AppImageTool の準備 ----"
if [ ! -f "$APPIMAGETOOL" ]; then
    echo "[INFO] AppImageTool が無いため取得します: $APPIMAGETOOL_URL"
    curl -fsSL "$APPIMAGETOOL_URL" -o "$APPIMAGETOOL"
    chmod +x "$APPIMAGETOOL"
    echo "[INFO] 取得完了: $APPIMAGETOOL"
else
    echo "[INFO] AppImageTool は取得済みです: $APPIMAGETOOL"
fi

# ---------------------------------------------------------------------
# [2/5] Nuitkaビルド
# ---------------------------------------------------------------------
echo ""
echo "---- [2/5] Nuitkaでバイナリをビルド中...（数分かかります）----"
cd "$ROOT_DIR"
uv run nuitka \
    --standalone --onefile \
    --enable-plugin=pyside6 \
    --company-name=ABATBeliever \
    --product-name="Strollon WebBrowser" \
    --file-description="Strollon WebBrowser" \
    --include-data-dir=resources/pdfjs=resources/pdfjs \
    Strollon.py
echo "[INFO] Nuitkaビルド完了"

if [ ! -f "$NUITKA_OUTPUT" ]; then
    echo "[ERROR] Failed to find Strollon.bin: $NUITKA_OUTPUT" >&2
    exit 1
fi
echo "[INFO] ビルド成果物: $NUITKA_OUTPUT ($(du -h "$NUITKA_OUTPUT" | cut -f1))"

# ---------------------------------------------------------------------
# [3/5] AppImage化
# ---------------------------------------------------------------------
echo ""
echo "---- [3/5] AppImageを作成中... ----"
mkdir -p "$APPDIR/usr/bin"
echo "[INFO] バイナリをAppDirにコピー中: $BIN_DEST"
cp "$NUITKA_OUTPUT" "$BIN_DEST"
echo "[INFO] chmod..."
chmod +x "$APPDIR/AppRun"
chmod +x "$BIN_DEST"
chmod +x "$APPDIR/app.png"
echo "[INFO] appimagetool 実行中..."
cd "$ROOT_DIR"
ARCH=$APPIMAGE_ARCH "$APPIMAGETOOL" "$APPDIR" "$APPIMAGE_OUTPUT"
chmod +x "$APPIMAGE_OUTPUT"
echo "[INFO] AppImage: $APPIMAGE_OUTPUT ($(du -h "$APPIMAGE_OUTPUT" | cut -f1))"

# ---- ここから先（tarball/.deb/.rpm）は AppDir 内の .desktop / app.png を流用 ----
DESKTOP_SRC="$(find "$APPDIR" -maxdepth 1 -name '*.desktop' | head -n1 || true)"
ICON_SRC="$APPDIR/app.png"
if [ -z "$DESKTOP_SRC" ] || [ ! -f "$ICON_SRC" ]; then
    echo "[ERROR] Strollon.AppDir に .desktop または app.png が見つかりません" >&2
    exit 1
fi
echo "[INFO] desktop source: $DESKTOP_SRC"
echo "[INFO] icon source   : $ICON_SRC"

# AppImage 単体では .desktop が自動配置されないため、手動統合用に .desktop / アイコンを同梱する
# （Exec= の書き換え手順は README.TXT を参照）。
cp "$DESKTOP_SRC" "$DIST_APPIMAGE/Strollon.desktop"
cp "$ICON_SRC" "$DIST_APPIMAGE/Strollon.png"
copy_release_docs "$DIST_APPIMAGE"
echo "[INFO] AppImage用の同梱物（.desktop/アイコン/ドキュメント）を配置しました: $DIST_APPIMAGE"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
echo "[INFO] work dir: $WORK_DIR"

# ---------------------------------------------------------------------
# [4/5] ポータブルtarball
# ---------------------------------------------------------------------
echo ""
echo "---- [4/5] tarball を作成中... ----"
TARBALL_ROOT="$WORK_DIR/tarball/${APP_NAME}-${VERSION}"
echo "[INFO] ステージング中: $TARBALL_ROOT"
mkdir -p "$TARBALL_ROOT"
cp "$NUITKA_OUTPUT" "$TARBALL_ROOT/$BIN_NAME"
chmod +x "$TARBALL_ROOT/$BIN_NAME"
cp "$DESKTOP_SRC" "$TARBALL_ROOT/strollon.desktop"
cp "$ICON_SRC" "$TARBALL_ROOT/strollon.png"

echo "[INFO] install.sh / uninstall.sh を生成中..."
cat > "$TARBALL_ROOT/install.sh" <<INSTALL_EOF
#!/usr/bin/env bash
# Strollon インストールスクリプト
#   ./install.sh          システム全体にインストール（要root, /opt配下）
#   ./install.sh --user   現在のユーザーのみ（~/.local配下, rootなしでOK）
set -e
HERE="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
BIN_NAME="$BIN_NAME"

if [ "\${1:-}" = "--user" ]; then
    PREFIX="\$HOME/.local/share/Strollon"
    BIN_DIR="\$HOME/.local/bin"
    APPS_DIR="\$HOME/.local/share/applications"
    ICON_DIR="\$HOME/.local/share/icons/hicolor/256x256/apps"
else
    if [ "\$(id -u)" -ne 0 ]; then
        echo "システム全体へのインストールには root 権限が必要です。" >&2
        echo "root なしでインストールする場合は ./install.sh --user を使ってください。" >&2
        exit 1
    fi
    PREFIX="/opt/Strollon"
    BIN_DIR="/usr/local/bin"
    APPS_DIR="/usr/share/applications"
    ICON_DIR="/usr/share/icons/hicolor/256x256/apps"
fi

echo "==> \$PREFIX にインストールします"
mkdir -p "\$PREFIX" "\$BIN_DIR" "\$APPS_DIR" "\$ICON_DIR"
cp "\$HERE/\$BIN_NAME" "\$PREFIX/\$BIN_NAME"
chmod +x "\$PREFIX/\$BIN_NAME"
ln -sf "\$PREFIX/\$BIN_NAME" "\$BIN_DIR/strollon"

sed "s#^Exec=.*#Exec=\$PREFIX/\$BIN_NAME %U#; s#^Icon=.*#Icon=\$ICON_DIR/strollon.png#" \\
    "\$HERE/strollon.desktop" > "\$APPS_DIR/strollon.desktop"
cp "\$HERE/strollon.png" "\$ICON_DIR/strollon.png"

command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "\$APPS_DIR" || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -f "\$(dirname "\$(dirname "\$ICON_DIR")")" || true

echo "==> 完了。'strollon' コマンド、またはアプリ一覧から起動できます。"
INSTALL_EOF
chmod +x "$TARBALL_ROOT/install.sh"

cat > "$TARBALL_ROOT/uninstall.sh" <<UNINSTALL_EOF
#!/usr/bin/env bash
set -e
if [ "\${1:-}" = "--user" ]; then
    PREFIX="\$HOME/.local/share/Strollon"
    rm -f "\$HOME/.local/bin/strollon"
    rm -f "\$HOME/.local/share/applications/strollon.desktop"
    rm -f "\$HOME/.local/share/icons/hicolor/256x256/apps/strollon.png"
else
    if [ "\$(id -u)" -ne 0 ]; then
        echo "システム全体からのアンインストールには root 権限が必要です。" >&2
        exit 1
    fi
    PREFIX="/opt/Strollon"
    rm -f /usr/local/bin/strollon
    rm -f /usr/share/applications/strollon.desktop
    rm -f /usr/share/icons/hicolor/256x256/apps/strollon.png
fi
rm -rf "\$PREFIX"
echo "==> アンインストール完了"
UNINSTALL_EOF
chmod +x "$TARBALL_ROOT/uninstall.sh"

TARBALL_OUT="$DIST_TARBALL/${APP_NAME}-${VERSION}-linux-${ARCH}.tar.xz"
echo "[INFO] tar.xz に圧縮中: $TARBALL_OUT"
tar -C "$WORK_DIR/tarball" -cJf "$TARBALL_OUT" "${APP_NAME}-${VERSION}"
echo "[INFO] tarball: $TARBALL_OUT ($(du -h "$TARBALL_OUT" | cut -f1))"
copy_release_docs "$DIST_TARBALL"

# ---------------------------------------------------------------------
# [5/5] .deb / .rpm
# ---------------------------------------------------------------------
echo ""
echo "---- [5/5] .deb / .rpm を作成中... ----"
echo "[INFO] パッケージ内容をステージング中..."
PKG_ROOT="$WORK_DIR/pkgroot"
mkdir -p "$PKG_ROOT$INSTALL_PREFIX"
cp "$NUITKA_OUTPUT" "$PKG_ROOT$INSTALL_PREFIX/$BIN_NAME"
chmod +x "$PKG_ROOT$INSTALL_PREFIX/$BIN_NAME"

mkdir -p "$PKG_ROOT/usr/share/applications"
sed "s#^Exec=.*#Exec=$INSTALL_PREFIX/$BIN_NAME %U#; s#^Icon=.*#Icon=$APP_NAME#" \
    "$DESKTOP_SRC" > "$PKG_ROOT/usr/share/applications/strollon.desktop"

mkdir -p "$PKG_ROOT/usr/share/icons/hicolor/256x256/apps"
cp "$ICON_SRC" "$PKG_ROOT/usr/share/icons/hicolor/256x256/apps/${APP_NAME}.png"

mkdir -p "$PKG_ROOT/usr/bin"
ln -sf "$INSTALL_PREFIX/$BIN_NAME" "$PKG_ROOT/usr/bin/$APP_NAME"
echo "[INFO] ステージング完了: $PKG_ROOT"

# ---------------------------------------------------------------------
# .deb の依存パッケージ（arm64）
# ---------------------------------------------------------------------
# `sudo apt install ./strollon_*.deb` が、Depends の不足パッケージを自動で入れる（`dpkg -i` 単体は依存を解決しない）。
# 一覧は PySide6 6.12.1 の wheel 同梱ライブラリの NEEDED（readelf -d）から作成。Qt を上げたら再確認すること。
# 旧名のまま書けば、t64 移行（Ubuntu 24.04 / Debian 13 以降）の前後どちらでも解決できる（t64 版が旧名を Provides する）。
# libasound2 だけは新旧を "|" で併記する。
# fuse3 は不要（FUSE を使うのは AppImage のみ）。
DEB_DEPENDS=(
    # --- glibc の下限 ---
    "libc6 (>= 2.38)"
    # --- Qt の xcb プラットフォームプラグイン（X11セッション）---
    libxcb-cursor0 libxkbcommon-x11-0
    libxcb-icccm4 libxcb-image0 libxcb-keysyms1 libxcb-randr0
    libxcb-render-util0 libxcb-render0 libxcb-shape0 libxcb-shm0
    libxcb-sync1 libxcb-xfixes0 libxcb-xkb1 libxcb-glx0
    libxcb1 libx11-6 libx11-xcb1 libice6 libsm6
    # --- Qt の Wayland プラットフォームプラグイン（Waylandセッション）---
    libwayland-client0 libwayland-cursor0 libwayland-egl1
    # --- Qt 本体 ---
    libfontconfig1 libfreetype6 libglib2.0-0 libbrotli1 libzstd1 
    libxkbcommon0 libgl1 libglx-mesa0 libegl1
    libglu1-mesa      # NEEDED には現れないが、動作確認済みの一覧にあったため維持（不要なら外せる）
    # --- QtWebEngine (Chromium) ---
    libnspr4 libnss3 libgbm1 libxkbfile1
    libxcomposite1 libxdamage1 libxfixes3 libxrandr2
    libxext6 libxtst6 libxcb-dri3-0 libdbus-1-3 libexpat1 libudev1
    # --- aarch64 版の QtWebEngine がシステムの共有ライブラリとして要求するもの（amd64 版の wheel には無い）---
    # AlmaLinux 10 では libminizip.so.1 が標準で提供されず、EPEL の minizip-ng-compat が必要。
    "libminizip1t64 | libminizip1" libsnappy1v5 libopus0
    libwebp7 libwebpdemux2 libwebpmux3 liblcms2-2
    # NEEDED には現れないが、動作確認済みの一覧にあったため維持（未検証）
    libatk1.0-0 libatk-bridge2.0-0 libcups2 libgtk-3-0
    "libasound2t64 | libasound2"
)
# 文字化け対策（Recommends は apt が既定で入れる。fc-cache は不要）
# libnotify-bin はデスクトップ通知用（アプリが notify-send を呼ぶ）
DEB_RECOMMENDS=( fonts-noto-cjk libnotify-bin )
# 診断用（glxinfo など）。動作には不要なので Suggests にとどめる
DEB_SUGGESTS=( mesa-utils )

join_comma() {
    local out="" x
    for x in "$@"; do out+="${out:+, }$x"; done
    printf '%s' "$out"
}

echo "[INFO] .deb をビルド中 (dpkg-deb)..."
DEB_ROOT="$WORK_DIR/deb_root"
cp -a "$PKG_ROOT" "$DEB_ROOT"
mkdir -p "$DEB_ROOT/DEBIAN"
INSTALLED_SIZE="$(du -sk "$PKG_ROOT" | cut -f1)"
cat > "$DEB_ROOT/DEBIAN/control" <<EOF
Package: $APP_NAME
Version: $VERSION
Section: web
Priority: optional
Architecture: $ARCH
Installed-Size: $INSTALLED_SIZE
Depends: $(join_comma "${DEB_DEPENDS[@]}")
Recommends: $(join_comma "${DEB_RECOMMENDS[@]}")
Suggests: $(join_comma "${DEB_SUGGESTS[@]}")
Maintainer: $MAINTAINER
Homepage: $URL
Description: $DESCRIPTION
EOF
DEB_OUT="$DIST_DEB/${APP_NAME}_${VERSION}_${ARCH}.deb"
dpkg-deb --build --root-owner-group "$DEB_ROOT" "$DEB_OUT"
echo "[INFO] .deb: $DEB_OUT ($(du -h "$DEB_OUT" | cut -f1))"
copy_release_docs "$DIST_DEB"

# ---------------------------------------------------------------------
# .rpm の依存（Requires）
# ---------------------------------------------------------------------
# パッケージ名はディストリごとに違うため、共有ライブラリの soname で書く（dnf / zypper が提供元を探して入れる）。
# 一覧の根拠は deb と同じ。64bit は末尾に "()(64bit)" が必要（例: libxcb-cursor.so.0()(64bit)）。
RPM_SONAMES=(
    # --- Qt の xcb プラットフォームプラグイン（X11セッション）---
    libxcb-cursor.so.0 libxkbcommon-x11.so.0
    libxcb-icccm.so.4 libxcb-image.so.0 libxcb-keysyms.so.1 libxcb-randr.so.0
    libxcb-render-util.so.0 libxcb-render.so.0 libxcb-shape.so.0 libxcb-shm.so.0
    libxcb-sync.so.1 libxcb-xfixes.so.0 libxcb-xkb.so.1
    libxcb-glx.so.0 libxcb.so.1 libX11.so.6 libX11-xcb.so.1 libICE.so.6 libSM.so.6
    # --- Qt の Wayland プラットフォームプラグイン（Waylandセッション）---
    libwayland-client.so.0 libwayland-cursor.so.0 libwayland-egl.so.1
    # --- Qt 本体 ---
    libfontconfig.so.1 libfreetype.so.6 libglib-2.0.so.0 libgthread-2.0.so.0
    libbrotlidec.so.1 libzstd.so.1 
    libxkbcommon.so.0 libGL.so.1 libEGL.so.1
    # --- QtWebEngine (Chromium) ---
    libnspr4.so libnss3.so libnssutil3.so libsmime3.so libgbm.so.1 libxkbfile.so.1
    libXcomposite.so.1 libXdamage.so.1 libXfixes.so.3 libXrandr.so.2
    libXext.so.6 libXtst.so.6 libxcb-dri3.so.0 libdbus-1.so.3 libexpat.so.1
    libudev.so.1 libasound.so.2
    # --- aarch64 版の QtWebEngine がシステムの共有ライブラリとして要求するもの（amd64 版の wheel には無い）---
    # RHEL 系では libminizip.so.1 を EPEL の minizip-ng-compat が提供する（事前に `sudo dnf install epel-release` が必要）。
    libminizip.so.1 libsnappy.so.1 libopus.so.0
    libwebp.so.7 libwebpdemux.so.2 libwebpmux.so.3 liblcms2.so.2
    # NEEDED には現れないが、動作確認済みの一覧にあったため維持（未検証）
    libatk-1.0.so.0 libatk-bridge-2.0.so.0 libcups.so.2 libgtk-3.so.0 libGLU.so.1
)
RPM_SO_SUFFIX="()(64bit)"
RPM_REQUIRES=""
for _so in "${RPM_SONAMES[@]}"; do
    RPM_REQUIRES+="Requires: ${_so}${RPM_SO_SUFFIX}"$'\n'
done
# glibc の下限（wheel の最大 GLIBC シンボルから算出）。古いディストリでは入れられないようにする。
# バージョン付きシンボルの書式は "(64bit)" のみ。
RPM_REQUIRES+="Requires: libc.so.6(GLIBC_2.38)(64bit)"$'\n'
# 文字化け対策。Recommends は存在しない名前でもエラーにならず無視される（名前は RHEL 系で確認。他は README で案内）。
RPM_REQUIRES+="Recommends: google-noto-sans-cjk-fonts"$'\n'
# デスクトップ通知用。パッケージ名はディストリごとに違うため、コマンドのパスで書く。
RPM_REQUIRES+="Recommends: /usr/bin/notify-send"$'\n'

echo "[INFO] .rpm をビルド中 (rpmbuild)..."
RPM_TOPDIR="$WORK_DIR/rpmbuild"
mkdir -p "$RPM_TOPDIR"/{SPECS,RPMS,BUILD,BUILDROOT,SOURCES,SRPMS}
SPEC="$RPM_TOPDIR/SPECS/${APP_NAME}.spec"
cat > "$SPEC" <<EOF
Name: $APP_NAME
Version: $VERSION
Release: 1
Summary: $DESCRIPTION
License: $LICENSE
URL: $URL
BuildArch: $RPM_ARCH
${RPM_REQUIRES}
%description
$DESCRIPTION

%install
mkdir -p %{buildroot}
cp -a $PKG_ROOT/. %{buildroot}/

%files
$INSTALL_PREFIX/$BIN_NAME
/usr/bin/$APP_NAME
/usr/share/applications/strollon.desktop
/usr/share/icons/hicolor/256x256/apps/${APP_NAME}.png
EOF
echo "[INFO] rpmbuild 実行中...（ログ: $WORK_DIR/rpmbuild.log）"
rpmbuild -bb --define "_topdir $RPM_TOPDIR" "$SPEC" > "$WORK_DIR/rpmbuild.log" 2>&1
BUILT_RPM="$(find "$RPM_TOPDIR/RPMS" -name '*.rpm' | head -n1)"
RPM_OUT="$DIST_RPM/$(basename "$BUILT_RPM")"
cp "$BUILT_RPM" "$RPM_OUT"
echo "[INFO] .rpm: $RPM_OUT ($(du -h "$RPM_OUT" | cut -f1))"
copy_release_docs "$DIST_RPM"

# ---------------------------------------------------------------------
# AppImage 用の依存インストールスクリプト
# ---------------------------------------------------------------------
# AppImage は依存を宣言できないため、deb / rpm と同じ一覧から生成して同梱する。
DEPS_OUT="$DIST_APPIMAGE/install-deps.sh"
RPM_CAPS=()
for _so in "${RPM_SONAMES[@]}"; do RPM_CAPS+=("${_so}${RPM_SO_SUFFIX}"); done
{
    cat <<'DEPS_HEAD'
#!/usr/bin/env bash
# Strollon AppImage の実行に必要なパッケージをインストールする
#   使い方: bash install-deps.sh
set -e
DEPS_HEAD
    declare -p DEB_DEPENDS DEB_RECOMMENDS RPM_CAPS
    cat <<'DEPS_BODY'

SUDO=""
[ "$(id -u)" -eq 0 ] || SUDO="sudo"

if command -v apt-get >/dev/null 2>&1; then
    $SUDO apt-get update
    pkgs=(fuse3 "${DEB_RECOMMENDS[@]}")
    for entry in "${DEB_DEPENDS[@]}"; do
        case "$entry" in libc6*) continue ;; esac
        # "a | b" はインストールできる方を選ぶ
        IFS='|' read -ra names <<< "$entry"
        chosen="${names[0]// /}"
        for name in "${names[@]}"; do
            if apt-get -s install "${name// /}" >/dev/null 2>&1; then
                chosen="${name// /}"
                break
            fi
        done
        pkgs+=("$chosen")
    done
    $SUDO apt-get install "${pkgs[@]}"
elif command -v dnf >/dev/null 2>&1; then
    $SUDO dnf install fuse3 /usr/bin/notify-send "${RPM_CAPS[@]}"
elif command -v zypper >/dev/null 2>&1; then
    $SUDO zypper install fuse3 /usr/bin/notify-send "${RPM_CAPS[@]}"
else
    echo "対応していないパッケージマネージャーです (apt / dnf / zypper のみ)" >&2
    exit 1
fi
DEPS_BODY
} > "$DEPS_OUT"
chmod +x "$DEPS_OUT"
echo "[INFO] 依存インストールスクリプト: $DEPS_OUT"

echo ""
echo "======================================================================"
echo "[INFO] Build Success! 生成物一覧 ($DIST_DIR):"
echo "  - AppImage/$(basename "$APPIMAGE_OUTPUT")  (+ install-deps.sh, Strollon.desktop, Strollon.png, LICENSE, ReleaseNote.txt, README.TXT)"
echo "  - tarball/$(basename "$TARBALL_OUT")  (+ LICENSE, ReleaseNote.txt, README.TXT)"
echo "  - deb/$(basename "$DEB_OUT")  (+ LICENSE, ReleaseNote.txt, README.TXT)"
echo "  - rpm/$(basename "$RPM_OUT")  (+ LICENSE, ReleaseNote.txt, README.TXT)"
echo "======================================================================"
