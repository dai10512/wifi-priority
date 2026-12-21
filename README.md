<img src="Resources/icon.svg" width="96" alt="アイコン" align="right">

# Wi-Fi 優先（WiFiPriority）

iPhone のテザリングにつないだまま家に帰ったとき、家の Wi-Fi が見えたら自動で乗り換える、macOS のメニューバーアプリです。
macOS は、つながっている Wi-Fi が切れない限り、より優先したい Wi-Fi に自分から乗り換えません。そのため、テザリングの通信量を気づかないうちに使い続けてしまう問題を解決します。

## 特徴

- **テザリングかどうかを IP アドレスで見分ける**：iPhone のインターネット共有は `172.20.10.0/28` を使う。今の Wi-Fi の名前は位置情報の許可がないと macOS が隠すため、名前に頼らない
- **ネットワークの変化と、一定間隔の両方で確認**：家に着いて Wi-Fi が見えても接続自体は変わらないので、テザリング中だけ60秒ごとに周りを探す
- **わざとテザリングにしたときは邪魔しない**：つないだ時点で優先 Wi-Fi がすでに見えていたら、意図的とみなして切り替えない。1時間止めるボタンもある
- **失敗しても繰り返さない**：切り替えに失敗したら、5分待ってから再挑戦
- **パスワードを持たない**：切り替えは `networksetup` で行い、保存済みの Wi-Fi のパスワードはキーチェーンのものが使われる

## 使い方

macOS 14 以降と Xcode（Swift 5.9）が必要です。

```sh
./build.sh                     # build/WiFiPriority.app を作る（アドホック署名）
open build/WiFiPriority.app
```

1. メニューバーのアイコンから「優先 Wi-Fi を編集…」を開き、乗り換えたい Wi-Fi の名前を1行に1つ書く（上ほど優先）
2. 周りの Wi-Fi の名前を読むために、位置情報の許可を求められたら許可する
3. 必要なら「ログイン時に起動」をオンにする

メニューバーのアイコンは、🏠 ふだん、🔗 テザリング中（見張っている）、⏸ 止めている、の3つの状態を表します。

## 構成

| ファイル | 中身 |
|---|---|
| `Sources/WiFiPriority/App.swift` | メニューバーと設定画面（SwiftUI の `MenuBarExtra`） |
| `Sources/WiFiPriority/Monitor.swift` | テザリングの判定・周りの Wi-Fi の検索・切り替え（CoreWLAN・Network・CoreLocation） |
| `Resources/` | アプリのアイコン（`icon.svg` が元の絵） |

## 技術

Swift・SwiftUI・CoreWLAN・Network（`NWPathMonitor`）・CoreLocation・ServiceManagement（ログイン項目）

## 補足

- 個人用に作ったもので、App Store 版や公証（notarization）はありません
- [MIT License](LICENSE)
