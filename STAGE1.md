# StickS3 K150 Stage 1

> この文書は整理前の検証記録です。利用者向けの現行手順は [README.md](README.md) を参照してください。

GPIO 11 / KEY1 は A、GPIO 12 / KEY2 は B に対応します。StickS3 は標準 ZMK BLE split peripheral、対照機は公開ボード定義 `nrf52840dk/nrf52840`（PCA10056）の central です。手元の実機との一致は未確認です。ホスト入力の検証には central の USB HID を使用します。

## 固定リビジョンと再現

専用の空ディレクトリに次を配置します。SDK は公式 Zephyr SDK 0.17.0 の ARM と ESP32-S3 用コンパイラーおよび host tools を使用します。SDK をホストの CMake レジストリーに登録する必要はありません。

```bash
mkdir ws
cd ws
git init zmk
git -C zmk fetch --depth=1 https://github.com/zmkfirmware/zmk.git 08a86e6690e06399334f8f52eca558ff12a09fbd
git -C zmk checkout --detach FETCH_HEAD
git init zephyr
git -C zephyr fetch --depth=1 https://github.com/zmkfirmware/zephyr.git 10ba6d0cb38bc3d258775d27982f707599320085
git -C zephyr checkout --detach FETCH_HEAD
python3 -m venv ../venv
source ../venv/bin/activate
pip install west==1.5.0 cmake==3.31.10 ninja esptool==4.14.0 -r zephyr/scripts/requirements-base.txt
mkdir .west
printf '[manifest]\npath = zephyr\n' > .west/config
west update --narrow -o=--depth=1 hal_espressif hal_nordic cmsis cmsis_6 hal_xtensa tinycrypt mbedtls picolibc segger
git init modules/lib/lvgl
git -C modules/lib/lvgl fetch --depth=1 https://github.com/zmkfirmware/lvgl.git f1db87ee98f1810328a8419572fa42a3b5f352ae
git -C modules/lib/lvgl checkout --detach FETCH_HEAD
west blobs fetch hal_espressif
git -C zmk apply /absolute/path/to/zmk-sticks3-module/patches/zmk-split-phy.patch
export WEST_WORKSPACE="$PWD" ZEPHYR_BASE="$PWD/zephyr"
export ZEPHYR_SDK_INSTALL_DIR="/absolute/path/to/zephyr-sdk-0.17.0"
/absolute/path/to/zmk-sticks3-module/build-stage1.sh central
/absolute/path/to/zmk-sticks3-module/build-stage1.sh peripheral
```

フォークは `v4.1.0+zmk-fixes`。ダウンロードが進まない場合、HAL の固定マニフェストに記載された GitHub の raw 資産は、同じコミットとパスの raw.githubusercontent.com から取得できます。今回、この方法で全78件をマニフェスト記載 SHA-256 と照合しました。

## 検証結果

- 両側のクリーンビルドが終了コード 0。ZMK の2つの PHY 更新オプションは、Zephyr の `BT_PHY_UPDATE` が有効な構成でのみ選択する。
- Central は445ステップ。生成 `.config` と Intel HEX は変更前と完全一致。PHY 更新、標準 BLE split、USB HID、`BT_SETTINGS`、`SETTINGS_NVS` を維持。
- Peripheral は429ステップ。ESP32-S3 内蔵 HCI、標準 BLE split、`BT_SETTINGS`、`SETTINGS_NVS` を有効にしてリンクし、HAL 同梱 esptool.py 4.8.1 でイメージを生成。両側とも KSCAN の非推奨警告とバッテリーノードに関するコンパイラー警告が残る。

## StickS3 peripheral の書き込み・復元

対象は M5Stack StickS3 K150（ESP32-S3、8 MB フラッシュ）。生成された `esp32` runner は ESP Simple Boot の `zmk.bin` 1ファイルを `0x0` に書き込む。別のブートローダーやパーティションファイルの指定はない。元ファームウェアと設定の復元用バックアップを用意してから進める。元のイメージが Stage 0 の確認済み `zephyr.bin` の場合は、同じフラッシュパラメーターと `0x0` でそのイメージを書き戻せる。設定領域まで元に戻すには別途バックアップが必要。

本人が対象の USB シリアルポートを確認し、シリアルモニターを閉じてから実行する。`COMx` は確認したポートに置き換える。例は esptool 4 系。

```powershell
Get-FileHash .\zmk.bin -Algorithm SHA256
py -m esptool --chip esp32s3 --port COMx --baud 115200 --before default_reset --after hard_reset write_flash -u --flash_mode dio --flash_freq 80m --flash_size 8MB 0x0 .\zmk.bin
```

`zmk.bin` は 431,700 バイト、SHA-256 は `af14f8f081916e127168950123fad9f5454d50ea3a09730cd427a4f0ca123a8f`。書き込み後、シリアルモニターで USB Serial/JTAG の COM ポートを開き、起動からのログを保存する。

## 検証用 central の書き込み・復元

PCA10056 を確認した本人が、専用 DK のデバッガー用 USB 端子を接続し、Nordic のプログラマーで Intel HEX の `zmk.hex` を書き込みます。事前に既存ファームウェアの元 HEX と必要な設定のバックアップを用意し、復元時は同じプログラマーで元 HEX を再書き込みします。生成された既定 runner は nrfjprog です。複数ボード接続時は書き込み対象のシリアル番号を指定してください。

```powershell
Get-FileHash .\zmk.hex -Algorithm SHA256
nrfjprog --program .\zmk.hex --sectorerase --verify --reset --snr <専用DKのシリアル番号>
```

検証用 HEX の SHA-256 は `1b84253d16d838a5f9d9cea317b8e4a6f6c925690ce37c11466a00746ecdeb56`（769,949 バイト）。DK のデバッガー側の仮想 COM を 115200/8N1 で開き、起動からのログをファイルに保存します。ホスト入力は DK の nRF 側 USB 端子を使用します。

両側の起動後、central の UART ログで split BLE の接続と購読を確認します。USB HID のキーイベントで KEY1 の A down/up、KEY2 の B down/up を個別に記録します。ボンド保存を待ち、peripheral と central をそれぞれ再起動して、再ペアリングなしで接続と同じ4イベントが再現するか確認します。実機の書き込み、ログ、接続、キー入力、再接続は未検証です。

StickS3 の最小 DTS は Hsiu-Chi Tsai による Zephyr `697b32395414c8f11a3199479dccf49b9338a1aa` の定義に基づきます。Apache-2.0 の表示はファイルに保持しています。
