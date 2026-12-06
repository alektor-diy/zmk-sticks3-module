# StickS3 K150 を ZMK の分割ペリフェラルとして使う

> **固定版のビルド条件:** ZMK `08a86e6690e06399334f8f52eca558ff12a09fbd` と Zephyr `10ba6d0cb38bc3d258775d27982f707599320085`（`v4.1.0+zmk-fixes`）で、west にこのモジュールを追加するだけでは K150 の BLE 有効ビルドは通りません。固定 ZMK が ESP32-S3 で未対応の PHY 更新オプションを無条件で選ぶためです。下記の既承認の[2行パッチ](patches/zmk-split-phy.patch)をローカルの固定 ZMK に明示的に適用してください。

対象は M5Stack StickS3 K150 の KEY1（GPIO 11）と KEY2（GPIO 12）です。K150 が標準 ZMK split BLE で位置の押下・解放を送り、セントラルがホスト向けのキーを決めます。ボード定義は同梱し、GPIO スキャンには ZMK の `zmk,kscan-gpio-direct` を使用します。

## 1. west に追加する

お使いの zmk-config の `config/west.yml` にある `manifest.projects` に次の項目を追加します。リビジョンの値を、このモジュールのレビュー済みコミット SHA に置き換えてください。非公開リポジトリの取得には、利用者自身の既存のアクセス権が必要です。

```yaml
    - name: zmk-sticks3-module
      url: https://github.com/alektor-diy/zmk-sticks3-module.git
      revision: REPLACE_WITH_MODULE_COMMIT
```

専用検証環境を新規作成するなら、[マニフェスト例](examples/zmk-config/config/west.yml)と[有効化設定](examples/zmk-config/config/sticks3_k150.conf)を専用ワークスペースの `config/` にコピーし、同様に SHA を設定します。このマニフェストは検証に必要な Zephyr モジュールを指定しています。既存キーボードの設定に追加する場合は、既存のマニフェスト全体をこの例で置き換えず、対象ハードウェアの既存依存も維持してください。

サンプルでは ZMK と Zephyr が冒頭の SHA に固定されます。Zephyr SDK 0.17.0 の ESP32-S3 用 Xtensa、nRF52840 をビルドする場合は ARM 用ツールチェーンもインストールします。Python 仮想環境で west、CMake、Ninja と Zephyr のビルド依存を入れます。検証時は Python 3.12、west 1.5.0、CMake 3.31.10 を使用しました。

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install west==1.5.0 cmake==3.31.10 ninja
# 新規ワークスペースの場合だけ
west init -l config
west update --narrow -o=--depth=1
python -m pip install -r zephyr/scripts/requirements-base.txt esptool==4.14.0
west blobs fetch hal_espressif
```

ワークスペースのルートで実行します。ESP32 側では固定 HAL が指定する BLE バイナリを取得します。手動で取得する場合も HAL マニフェスト記載の SHA-256 と照合してください。

## 2. K150 の2ボタンを有効にしてビルドする

zmk-config の `config/sticks3_k150.conf` に次の1行を追加します。

```ini
CONFIG_STICKS3_STAGE1=y
```

既定値は `n` です。専用サンプルで `n` にすると、ボードのGPIO定義を保持したまま、モジュールは split BLE を有効化しません。この項目は K150 側だけに設定します。

ワークスペースのルートで固定 SHA を確認し、初回のパッチ適用を行います。適用済みか確認するには `git -C zmk apply --reverse --check "$PWD/zmk-sticks3-module/patches/zmk-split-phy.patch"` を利用できます。ZMK を更新した場合は該当 SHA と必要なパッチを再確認してください。

```bash
git -C zmk rev-parse HEAD
git -C zephyr rev-parse HEAD
git -C zmk apply --check "$PWD/zmk-sticks3-module/patches/zmk-split-phy.patch"
git -C zmk apply "$PWD/zmk-sticks3-module/patches/zmk-split-phy.patch"

export Zephyr_DIR="$PWD/zephyr/share/zephyr-package/cmake"
# インストールした SDK のディレクトリを指定
export ZEPHYR_SDK_INSTALL_DIR="SDKのインストール先"
west build -p always -s zmk/app -b sticks3_k150/esp32s3/procpu -d build-sticks3 -- \
  -DZMK_CONFIG="$PWD/config" -DUSER_CACHE_DIR="$PWD/.zephyr-cache"
```

成果物は `build-sticks3/zephyr/zmk.bin` です。`runners.yaml` の ESP32 runner は ESP Simple Boot の単一イメージを `0x0`、DIO、80 MHz、8 MB で扱います。生成された `.config` で `CONFIG_STICKS3_STAGE1=y`、`CONFIG_ZMK_SPLIT_BLE=y`、`CONFIG_BT_SETTINGS=y`、`CONFIG_SETTINGS_NVS=y` を確認します。

## 3. セントラルを選ぶ

### 検証専用 XIAO nRF52840 Plus（非 Sense）

この構成はローカルキーを持たない対照機で、StickS3 の位置 0/1 を A/B として USB HID に出力します。既存 iOra の機能を維持した設定は次節です。

```bash
module="$PWD/zmk-sticks3-module"
west build -p always -s zmk/app -b xiao_nrf52840_plus/nrf52840 -d build-xiao -- \
  -DKEYMAP_FILE="$module/config/stage1.keymap" \
  -DDTC_OVERLAY_FILE="$module/config/central.overlay" \
  "-DEXTRA_CONF_FILE=$module/config/central.conf;$module/config/xiao-plus.conf" \
  -DUSER_CACHE_DIR="$PWD/.zephyr-cache"
```

成果物は `build-xiao/zephyr/zmk.uf2`。公式の Plus 用 S140 v7 配置でアプリ開始アドレスは `0x27000` です。実機のブートローダーと復元手段が未確認のため、書き込みは保留です。以前の PCA10056 用 HEX を XIAO に使用しないでください。

### 既存 iOra の機能を維持して追加する

本人が、既存の board、shield、スキャン、物理レイアウト、レイヤー、ホスト出力を維持した上で調整します。現行 iOra の具体的な構成は未確認です。既存セントラルには互換の ZMK split BLE と、既存ペリフェラルに加えて1台分の空きが必要です。`CONFIG_ZMK_SPLIT_BLE_CENTRAL_PERIPHERALS`、`CONFIG_BT_MAX_CONN`、`CONFIG_BT_MAX_PAIRED` を現在の構成に照らして確認してください。固定版ではホスト用 BLE プロファイル枠は `BT_MAX_PAIRED - ZMK_SPLIT_BLE_CENTRAL_PERIPHERALS` です。登録は新たなボンドを作成します。既存ボンドを消して空きを作る前提では進めないでください。

セントラルは数値の位置を受け取るため、既存キーや別ペリフェラルと異なる2位置を使います。以下は、既存位置 0/1 を持つ 1×2 キーボードに位置 2/3 を追加する**説明用の例**です。実際には現在のマップ、レイヤー、物理レイアウトの要素数に合わせてください。専用テストの `central.overlay` は既存のスキャンを置き換える構成なので、iOra に取り込まないでください。

セントラルの既存 transform（ここでは `existing_transform`）に未使用の仮想行を追加し、既存順序を維持します。

```dts
#include <dt-bindings/zmk/matrix_transform.h>

&existing_transform {
    rows = <2>;
    columns = <2>;
    map = <RC(0,0) RC(0,1) RC(1,0) RC(1,1)>;
};
```

そのセントラルの各レイヤーで従来のバインディングを先頭に残し、末尾に2件追加します。例としてベースレイヤーは `bindings = <&kp C &kp D &kp A &kp B>;`。ここで C/D は既存の例、A/B は追加の例です。必要な物理レイアウトや位置マップも同じ位置数に揃えます。

K150 の zmk-config に `sticks3_k150.keymap` を用意し、ボード付属の同名ファイルを出発点に下記を追加します。K150 の物理スキャン行 0 を仮想行 1 として扱い、KEY1/KEY2 を位置 2/3 にします。付属ファイルのベースレイヤーも `bindings = <&none &none &kp A &kp B>;` のように4位置に揃えてください。ホストに出るキーはセントラル側の割り当てが決めます。

```dts
#include <dt-bindings/zmk/matrix_transform.h>

&key_positions {
    rows = <2>;
    columns = <2>;
    row-offset = <1>;
    map = <RC(0,0) RC(0,1) RC(1,0) RC(1,1)>;
};
```

セントラルも専用テスト用コマンドではなく、本人の通常の board／shield・キーマップでビルドします。接続枠や位置を確保できない場合は、StickS3 側の変更だけでは独立した2キーを追加できません。

## 4. 本人が行う書き込み・検証

本人が対象基板、ブートローダー、元のファームと設定・ボンドのバックアップ、復元手段を確認するまでは書き込まないでください。復元イメージは今回の成果物に含まれません。アプリを書き戻すだけで設定やボンドが戻るとは限りません。

1. 使うイメージの SHA-256 を記録・照合します。K150 の書き込み先は `0x0` です。対象ポートを確定した本人が、生成済み runner の引数を確認し、シリアルモニターを閉じてから `west flash -d build-sticks3 --esp-device PORT` の `PORT` を実際のポートに置き換えます。XIAO 用 UF2 と K150 用 BIN はそれぞれ専用です。
2. 本人が用意したセントラルをデータ対応 USB ケーブルでホストに接続し、USB HID を確認します。専用 XIAO 構成では USB CDC のログも取得できます。split BLE の接続と位置状態の購読を確認します。
3. HID のキーイベントを表示できるツールで、KEY1 単独の down/up と KEY2 単独の down/up を記録します。A/B を割り当てた例なら `A down → A up → B down → B up` です。既存構成に追加した場合は従来のキーも確認します。
4. ボンドの保存を待ち、各機器を順に再起動して、再登録なしに再接続し、同じ4イベントが得られるか確認します。

## 整理後のビルド確認

新規の専用 west ワークスペースでサンプルのプロジェクト解決と標準モジュール探索を使いました。3つのローカルチェックアウトを取得元とし、既取得の依存はマニフェスト記載 SHA と照合して再利用しました。モジュール探索に `ZMK_EXTRA_MODULES` を追加せず、K150 有効・無効と XIAO Plus のビルドが終了コード 0 でした。位置を 2/3 にずらす K150 例は、Devicetree 生成まで確認しました。

| ビルド | サイズ | 検証時の SHA-256 |
| --- | ---: | --- |
| K150 有効 `zmk.bin` | 431,748 B | `5274492ac15dd06ba1cbcccff1fc11e9415eaf5e4924ff4520c2c20b4cd19f1b` |
| K150 無効 `zmk.bin`（OFF 確認用） | 140,400 B | `f1f345b8509c23130ea1e9c4d6453469f8825bace9c68e95295493a7d0728320` |
| XIAO Plus 対照機 `zmk.uf2` | 530,432 B | `2dab4cf7e484b1675a105bfc6667066ad5ed8065b18f7d77fbcebd470f84fe6e` |

上記は検証環境の出力です。このソース配布物にはイメージを同梱しません。実機への書き込み、BLE、USB HID、キー、再接続は未検証です。

## ライセンスと移植元

Apache-2.0 の本文は [LICENSE-Apache-2.0](LICENSE-Apache-2.0) を参照してください。K150 の DTS は Hsiu-Chi Tsai による Zephyr `697b32395414c8f11a3199479dccf49b9338a1aa` の M5Stack StickS3 ボード定義を参照し、元の著作権と SPDX 表示を保持しています。XIAO Plus の DTS は公式 Zephyr 定義（Nordic Zephyr `df996579e0828e0d71c0c57e1504fbc9dadc5b6a`）の最小移植で、Zephyr Project Contributors の表示を保持しています。PHY パッチが対象とする ZMK ファイルは MIT です。
