# XIAO nRF52840 Plus と StickS3 の対照検証

> この文書は整理前の検証記録です。利用者向けの現行手順は [README.md](README.md) を参照してください。

## 既存 iOra を使える条件

既存 iOra のビルド設定・キーマップ・ボンドは未確認。StickS3 を追加できるのは、現行ファームが互換の標準 ZMK split BLE central で、既存ペリフェラルを維持したまま `ZMK_SPLIT_BLE_CENTRAL_PERIPHERALS` に空きがあり、接続数とボンド容量にも余裕がある場合です。固定 ZMK では central が周辺機のアドレスを設定に保存し、空きがない場合は追加を拒否します。既存ボンドの消去を前提にしません。新規登録自体は新しいボンドを書き込むので、ペアリング状態の変更を保留している間は実施しません。

StickS3 は位置と押下状態を送ります。A/B を決めるのは central の有効レイヤーのキーマップです。現イメージの位置は KEY1=0、KEY2=1。すでに central に衝突しない A/B の位置がある場合は、StickS3 側の位置だけ合わせられます。空きスロット、位置、A/B 割当がなければ、既存キーを維持して独立入力を追加するには central の設定変更が必要です。位置範囲は central のレイアウト内である必要があります。

根拠は固定 ZMK の `app/src/ble.c`、`app/include/zmk/ble.h`、`app/src/split/bluetooth/{central,service}.c`、`app/src/keymap.c` です。

## 独立テスト用 central の再現

対象は Seeed Studio XIAO nRF52840 Plus（非 Sense）。公式 Plus 定義は `xiao_nrf52840_plus` を使用します。固定 Zephyr 4.1 に Plus 定義がないため、このモジュールに USB・UF2 に絞った `xiao_nrf52840_plus/nrf52840` を追加しました。Nordic の公式 Zephyr ソース `df996579e0828e0d71c0c57e1504fbc9dadc5b6a` の Plus DTS と、固定 Zephyr の同名 UF2 S140 v7 パーティション定義を照合しました。アプリ領域は `0x27000` から `0xEC000` 未満です。以前の PCA10056 用 HEX は XIAO に使用しないでください。

STAGE1.md の固定ワークスペース、PHY パッチ、SDK 0.17.0 を準備して `./build-stage1.sh xiao-plus` を実行します。ZMK は `08a86e6690e06399334f8f52eca558ff12a09fbd`、Zephyr は `10ba6d0cb38bc3d258775d27982f707599320085`。出力は west ワークスペース内の `build-xiao-plus/zephyr/zmk.uf2` です。

クリーンビルド終了コード 0。UF2 の1036ブロックを検査し、nRF52840 family ID `0xada52840` と書き込み範囲 `0x27000–0x67BFF` を確認しました。両側は同じ固定 ZMK の標準 split サービス／位置特性 UUID、16バイトの位置ビット列、LE Secure Connections、BT settings/NVS を使います。検証 central は split peripheral 1台を受け入れ、ホストへの入力を USB HID で出します。

- `central/zmk.uf2`、530,432バイト、SHA-256 `2dab4cf7e484b1675a105bfc6667066ad5ed8065b18f7d77fbcebd470f84fe6e`
- `peripheral/zmk.bin`、431,700バイト、SHA-256 `af14f8f081916e127168950123fad9f5454d50ea3a09730cd427a4f0ca123a8f`。前回の StickS3 K150 イメージを再利用。

## 実機検証の前提

実機の型番、Adafruit nRF52 UF2 ブートローダーとメモリ配置、既存ファーム・設定・ボンドのバックアップと復元手段は未確認です。書き込み手順は保留します。本人がすべて確認した後に限り、独立した検証対象に書き込めます。既存 iOra の機能をこのテストイメージで検証する構成ではありません。

専用の対照構成を準備できた後、central の USB シリアルログで split BLE の接続と位置特性の購読を確認します。USB HID イベントを記録し、KEY1 単独で A の down/up、KEY2 単独で B の down/up が出ることを確認します。ボンド保存後、peripheral と central を順に再起動し、再登録なしで接続と4イベントが再現するかを確認します。ここまでの実機操作は未検証です。
