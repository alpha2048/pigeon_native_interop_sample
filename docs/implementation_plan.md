# 実装計画と経緯: 旧Pigeon版の追加・性能比較・pub workspace化

## 目的

1. 旧バージョンのPigeonで同じアプリ（保存・読出し5ボタン）を実装する
2. 新（Pigeon 30 / Native Interop）と旧（Platform Channel）の呼出し性能を比較する
3. 2つのアプリをpub workspaceで1リポジトリ管理する

3つとも完了しています。性能比較の結果は [benchmark.md](benchmark.md) にあります。

## フェーズ

| # | 内容 | 実施場所 |
| --- | --- | --- |
| 0 | Flutter（mise）・Android SDK導入、セットアップスクリプト保存 | クラウド |
| 1 | 現行アプリを `apps/native_interop` へ移動してworkspace化。analyze / testで確認 | クラウド |
| 2 | 共通UIを `packages/interop_shared` に抽出し、アダプタ経由で現行アプリを接続 | クラウド |
| 3 | 旧アプリ `apps/method_channel`（Pigeon 28.1.0）を作成。Kotlin / Swift実装、widget / integration test | クラウド（iOSビルドはMac） |
| 4 | ベンチマークの計測・画面・drive用テスト・比較スクリプト | クラウド |
| 5 | 自動計測スクリプト `bin/run_benchmarks.dart`（端末検出・両アプリの交互実行・集計。iOS実機は `devicectl`） | クラウド |
| 6 | iOS・Androidの実機で計測し、`docs/benchmark.md` に結果と考察をまとめる | 実機（ユーザー環境） |

## 旧バージョンの選定

| 候補 | 方式 | 備考 |
| --- | --- | --- |
| **28.1.0（採用）** | Platform Channel（`BasicMessageChannel`） | Native Interop導入（29.0.0）直前の最終版。28.0.0から `@async` HostApiがKotlin `suspend` / Swift `async` になったため、ネイティブ実装のシグネチャを30と揃えられる |
| 29.2.0 | Native Interop（Preview）＋Channel | 30.0.0でengine単位の登録に変わる前の最終版。「Channel vs Native Interop」ではなく「29→30の差」の比較になる |

依存制約（`sdk: ^3.11.0`、`analyzer >=13 <15` など）は28.1.0〜30.0.0で同一のため、Flutter 3.47.9 / Dart 3.13.7でそのまま使える。

## pub workspace化

### 制約と対処

- workspaceは全メンバーで依存を1つに解決するため、`pigeon: 30.0.0` と `pigeon: 28.1.0` を同じworkspaceのdev_dependenciesに同居させられない。
- 旧Pigeonの生成コードは実行時にpigeonパッケージへ依存しない。そのため旧アプリはpigeonを依存に持たず、workspace外の `tools/pigeon_v28/`（`resolution: workspace` なし）から `dart run bin/generate.dart` を実行する。

### 移動時の対応

- `android/app/build.gradle.kts` の `flutter { source = "../.." }`、`pigeons/greeting.dart` の相対パス、`tool/pigeon/*.dart` の `Platform.script.resolve('../..')` はアプリ配下で閉じているので、アプリごと移動してそのまま動いた。
- workspaceでは `.dart_tool/package_config.json` がルートに作られるが、jnigen / swiftgenは移動後もそのまま動いた。
- 2アプリを同じ端末に同時インストールできるよう、applicationId（`com.example.pigeon_native_interop_sample` / `com.example.pigeon_method_channel_sample`）とBundle ID（`com.example.pigeonNativeInteropSample` / `com.example.pigeonMethodChannelSample`）を分けた。
- `.vscode/launch.json` に2アプリ分の起動構成を置いた。`mise.toml` はルートに残した。

## 性能比較の設計

### 計測対象

アプリの `GreetingApi` の `getGreeting` / `saveDataSync` / `saveDataAsync` だけを、アプリのボタンと同じ `GreetingClient` 経由で計測する。計測専用のAPIは追加しない。

### 計測方法

- Dart側で `Stopwatch` を使う。ウォームアップの後、1000回（保存系は200回）×5ラウンド計測し、1回あたりの中央値・p95・ops/sを出す。
- 計測は **profile / releaseモード・実機**。debug（JIT）とエミュレータの数値は採用しない。
- Androidは `integration_test/benchmark_test.dart` から `binding.reportData` で結果を出し、`flutter drive --profile` でJSONを受け取る。
- 手動確認用に、アプリ内にベンチマーク画面を設ける（共通パッケージ）。

### iOS実機で `flutter drive` を使わない理由

最初はiOSも `flutter drive` で計測していたが、Mac側のドライバがアプリのDart VM Serviceに接続できず、アプリが一時停止した白い画面のまま止まった（`The Dart VM Service was not discovered after 60 seconds`）。そこでiOS実機では、起動するとすぐ計測して結果をアプリ内に保存するエントリポイント `lib/benchmark_main.dart` をビルドし、`xcrun devicectl` でインストール・起動・結果の取り出しを行う方法に変えた。

### Maestroを使わない理由

Maestroなどの画面操作ツールでベンチマーク画面のボタンを押す方法も考えられるが、次の理由で使っていない。

- Maestroが公式に対応するiOSはシミュレータだけで、実機には外部のフォークやクラウドサービスが必要になる。シミュレータではprofileモードで計測できない
- 結果の取り出しが難しい。今の方法では、AndroidはJSONを `flutter drive` で、iOSはアプリが保存したJSONを `devicectl` で直接受け取れる
- Flutter SDKとXcodeに含まれるツールだけで動く

## クラウドでできること・できないこと

- できる: Flutter（miseで `mise.toml` に書いたバージョンを導入）によるanalyze / widget test、workspace構成、PigeonのDart / Kotlin / Swift生成（両バージョン）。Android SDKも導入済みなので、JNIバインディングの再生成（jnigen）、Kotlinのコンパイル、APKビルドもできる。
- macOSが必要: FFIバインディング再生成（swiftgen / ffigen）、iOSビルド。Pigeon定義を変えたときは、Macで `greeting.g.ffi.dart` などを再生成する。
- 実機が必要: integration test・ベンチマーク計測。クラウドのコンテナにはKVMが無く、Androidエミュレータも動かせない。
