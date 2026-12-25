# 性能比較: Native Interop（Pigeon 30）と Platform Channel（Pigeon 28.1.0）

両アプリの `GreetingApi`（`apps/*/pigeons/greeting.dart`）を同じ回数呼び出し、Dartから呼んで結果が返るまでの時間を比べます。KotlinとSwiftの実装は両アプリで同じなので、差はPigeonの呼出し方式（Native Interop / Platform Channel）によるものです。

## 結果のまとめ

| API | iOS（FFI） | Android（JNI） |
| --- | --- | --- |
| `getGreeting`（同期） | 約15倍速い | 約15倍速い |
| `saveDataSync`（同期） | 約19倍速い | 約7倍速い |
| `saveDataAsync`（`@async`） | 約1.2倍遅い | 約13倍速い |

- iOSの `saveDataAsync` を除いて、Native Interopの方が速い。同期のAPIは約7〜19倍速い。
- `@async` のAPIは、Androidでは大きく速く、iOSでは少し遅い。
- Native Interopの同期呼出しは呼んだスレッド（UIスレッド）を止める。今回の処理は数µs〜十数µsなので問題にならないが、重い処理を同期にすると画面が止まる。Androidでは `@async` と `withContext(Dispatchers.IO)` を使っても呼び出したスレッドで動くので、同じ注意が必要（[Android](#android)を参照）。

## 計測するAPI

アプリのボタンが使うのと同じ `GreetingClient` を通して呼びます。

| ケース | 中身 | 1ラウンドの回数 |
| --- | --- | ---: |
| `getGreeting` | 保存値をネイティブで読み、OS情報と合わせて返す | 1000 |
| `saveDataSync` | 同期のホストAPIで保存（Android `SharedPreferences.commit()` / iOS `UserDefaults.set`） | 200 |
| `saveDataAsync` | `@async`（Kotlin `suspend` / Swift `async`）のホストAPIで保存 | 200 |

保存系は回数を少なくしています。保存する値は「Flutterで保存」ボタンと同じ形式（`保存日: <日時>`）なので、計測後の保存値もボタンで保存したものと同じ形になります。

## 計測方法

`packages/interop_shared/lib/src/benchmark/` に実装があり、両アプリで同じコードを使います。

1. ケースごとに、計測前に1回呼んで動作を確認する（`getGreeting` は `Hello, ` で始まるか、保存系は保存した値を `getGreeting` で読み戻せるか）。失敗したケースはエラーとして記録し、残りのケースは続行する（Androidの `flutter drive` では、失敗したケースがあるとその回は失敗になり、結果のJSONは保存されない。内容はログで確認する）
2. ウォームアップとして100回呼ぶ（計測しない）
3. 5ラウンド計測する。1回ごとに `Stopwatch` で時間を取り、全サンプルから中央値・p95・p99を出す。ops/sは総呼出し回数÷総時間
4. ラウンドの間で `Future.delayed(Duration.zero)` を挟み、画面を更新する

## 結果の詳細

各値は3回の中央値（括弧内はp95）です。比は Native Interop ÷ Platform Channel で、1未満なら Native Interop が速いことを示します。

### iOS

| 端末 | OS | ビルド | 日付 | 計測 |
| --- | --- | --- | --- | --- |
| iPhone SE（第2世代） | iOS 27.2.1 (24B156) | profile | 2026-12-24 | 自動計測、各アプリ3回（交互） |

| ケース | Platform Channel（Pigeon 28.1.0） | Native Interop（Pigeon 30.0.0） | 比 |
| --- | ---: | ---: | ---: |
| `getGreeting` | 89.2µs (173) | 5.79µs (18.9) | 0.06 |
| `saveDataSync` | 50.6µs (159) | 2.67µs (4.08) | 0.05 |
| `saveDataAsync` | 177µs (337) | 214µs (425) | 1.21 |

3回それぞれの中央値（単位はµs）です。

| ケース | Platform Channel | Native Interop |
| --- | --- | --- |
| `getGreeting` | 40.5 / 90.0 / 89.2 | 5.79 / 5.83 / 5.79 |
| `saveDataSync` | 33.6 / 52.8 / 50.6 | 2.63 / 2.98 / 2.67 |
| `saveDataAsync` | 177 / 173 / 182 | 244 / 210 / 214 |

- 同期のAPIは、3回の中央値で比べるとNative Interopが約15〜19倍速い。各回の値では、`getGreeting` は40〜90µsから約5.8µs、`saveDataSync` は34〜53µsから約2.7µsになった。Platform Channelは呼出しをメッセージに変換してメインスレッドのキューに積み、返信を非同期に受け取るため、1回あたり数十µsかかる。Native InteropはDartから直接ネイティブの関数を呼ぶので、この往復がない。`saveDataSync` が短いのはiOSの `UserDefaults.set` がメモリ上で書き込み、ディスクへの保存は後で行うため。
- `@async` のAPIは、3回ともNative Interopの方が少し遅い。どちらも約200µsで、同期のAPIと比べるとNative Interopでは一桁以上、Platform Channelでは約2〜3.5倍遅い。Swift側の `async`（`Task.detached` で保存し、その完了を待つ）にかかる時間が大部分を占めると考えられる。Native Interopの方が遅くなる理由は調べていない。
- 同期のAPIのばらつきはPlatform Channelの方が大きい。Native Interopは3回ともほぼ同じ値だった。Platform Channelは1回目だけ速く（`getGreeting` で40.5µs、2・3回目は約90µs）、メインスレッドのキューで順番を待つぶん端末の状態の影響を受けやすいと考えられる。`saveDataAsync` は逆に、Native Interop（210〜244µs）の方がPlatform Channel（173〜182µs）よりばらついた。

### Android

| 端末 | OS | ビルド | 日付 | 計測 |
| --- | --- | --- | --- | --- |
| Pixel 6a | Android（ビルド DP11.261030.003） | profile | 2026-12-24 | 自動計測、各アプリ3回（交互） |

| ケース | Platform Channel（Pigeon 28.1.0） | Native Interop（Pigeon 30.0.0） | 比 |
| --- | ---: | ---: | ---: |
| `getGreeting` | 92.8µs (130) | 6.31µs (11.5) | 0.07 |
| `saveDataSync` | 114µs (140) | 16.4µs (20.4) | 0.14 |
| `saveDataAsync` | 686µs (1264) | 54.2µs (66.7) | 0.08 |

3回それぞれの中央値（単位はµs）です。

| ケース | Platform Channel | Native Interop |
| --- | --- | --- |
| `getGreeting` | 92.8 / 92.3 / 92.8 | 5.86 / 6.31 / 6.84 |
| `saveDataSync` | 114 / 113 / 114 | 15.0 / 16.4 / 17.0 |
| `saveDataAsync` | 686 / 600 / 751 | 51.9 / 54.2 / 55.7 |

- 3つともNative Interopが速い。`getGreeting` は約15倍、`saveDataSync` は約7倍、`saveDataAsync` は約13倍速い。同期のAPIの傾向はiOSと同じ。
- iOSと違い、`@async` でもNative Interopが大きく速い。Platform Channelでは約690µsかかり、回ごとのばらつき（600〜751µs）も大きい。Platform Channel版は、メインスレッドで始めたコルーチンからIOスレッドへ移って保存し、結果をメインスレッドに戻してから返信するため、スレッドの切替えと処理待ちが加わると考えられる。Native Interop版（jni 1.1.2）は、呼出し元のコルーチンが最初から `Dispatchers.IO` のコンテキストを持つので、`withContext(Dispatchers.IO)` でもスレッドが切り替わらない。呼び出したスレッドで保存してそのまま返るため、約54µsで済むと考えられる。スレッドの動きはソースから確認したもので、実機でスレッド名は出していない。
- `saveDataAsync` のばらつきは、Platform Channel（600〜751µs）の方がNative Interop（51.9〜55.7µs）より大きい。同期のAPIはどちらの方式もばらつきが小さく、幅は `getGreeting` がPlatform Channelで0.5µs、Native Interopで約1µs、`saveDataSync` が1µsと2µsだった。

### 計測の制約

- 保存系のケースは毎回同じ値を保存する。Androidの `SharedPreferences.commit()` は値が変わらなければファイルに書き込まず、iOSの `UserDefaults` もディスクへの保存を後で行う。そのため保存系の時間には、実際のディスクへの書込みはほとんど含まれない。
- 各OSとも1台、各アプリ3回の結果。

## 実行方法

**profileまたはreleaseモード・実機**で、2つのアプリを**同じ端末**で計測してください。debugモード（JIT）やエミュレータの数値は比較に使えません。

### 自動計測

接続した実機を検出し、両アプリを交互に繰り返し計測して、比較表まで作ります。リポジトリのルートで実行します。

```sh
dart run packages/interop_shared/bin/run_benchmarks.dart            # 接続中の実機すべて、各アプリ3回
dart run packages/interop_shared/bin/run_benchmarks.dart -d <device-id> --runs 5
dart run packages/interop_shared/bin/run_benchmarks.dart --iteration-scale 0.1 --runs 1   # 短時間の動作確認
dart run packages/interop_shared/bin/run_benchmarks.dart --dry-run -d <device-id>  # 実行するコマンドの確認だけ（iOS実機は接続しておく）
```

| オプション | 既定値 | 内容 |
| --- | --- | --- |
| `-d, --device` | 接続中の実機すべて | 端末ID（`flutter devices` のID）。複数指定できる |
| `-n, --runs` | 3 | 端末ごとに各アプリを何回実行するか |
| `--app` | `method_channel`, `native_interop` | 実行するアプリ。最初のアプリが比の基準 |
| `--mode` | `profile` | `debug` はAndroid・エミュレータでの動作確認用（数値は比較に使えない）。iOS実機では使えない |
| `--rounds` | アプリの既定（5） | 1ケースの計測ラウンド数 |
| `--iteration-scale` | 1.0 | 1ラウンドの呼出し回数に掛ける倍率。`0.1` で短時間の動作確認 |
| `--emulators` | なし | `-d` を省略したとき、エミュレータ・シミュレータも対象にする（`flutter drive` で実行） |
| `--ios-timeout` | 30 | iOS実機で1回の結果を待つ時間（分） |
| `--out` | `benchmark_results/<日時>/` | 出力先 |
| `--flutter` | `flutter` | flutterコマンド（`fvm flutter` などを使う場合はラッパーのパス） |
| `--xcrun` | `xcrun` | `devicectl` を呼ぶxcrunコマンド |

端末の種類によって計測の仕方が違います。

| 端末 | 方法 |
| --- | --- |
| Android実機 | 各アプリのフォルダで `flutter drive --profile` を実行し、`integration_test/benchmark_test.dart` の結果をJSONで受け取る |
| iOS実機 | 計測用のエントリポイント `lib/benchmark_main.dart` を `flutter build ios --profile` でビルドし、`xcrun devicectl` でアンインストール→インストール→起動する。アプリは起動するとすぐ計測し、進み具合と結果を画面に表示して、結果をアプリ内の `Documents/benchmark_<app>.json` に保存する。Mac側は `devicectl device copy from` でこのファイルが取れるまで5秒ごとに確認し、取れたら次へ進む |

iOSで `flutter drive` を使わないのは、Mac側のドライバがアプリのDart VM Serviceに接続できないと、アプリが一時停止した白い画面のまま止まるためです（`The Dart VM Service was not discovered after 60 seconds`）。`devicectl` の方法はこの接続を使いません。ビルドはアプリごとに1回だけ行い、各回で使い回します。Maestroなどの画面操作ツールを使わない理由は [implementation_plan.md](implementation_plan.md#maestroを使わない理由) にあります。

#### Androidの準備

- Pixelなどの実機で開発者向けオプションの「USB デバッグ」をオンにし、USBでつないで許可する
- 開発者向けオプションの「スリープモードにしない」をオンにしておくと、計測中に画面が消えない

#### iOSの準備

- Xcode 15以降とiOS 17以降の実機（`xcrun devicectl` が使えること）
- Xcodeで両アプリの `Runner` に署名（Team）を設定しておく。Bundle IDが使えないと表示されたら、一意な値に変える。起動が `not been explicitly trusted` で失敗する場合は、端末の「設定 > 一般 > VPNとデバイス管理」で開発元を信頼する
- 計測中は端末のロックを解除したままにする。「設定 > 画面表示と明るさ > 自動ロック」を「なし」にしておく（アプリがバックグラウンドに回ると計測が止まる）
- 各回でアプリをアンインストールしてから入れ直すので、前回の結果や保存値は残らない

#### 実行の順序と出力

- 1回目は `method_channel` → `native_interop`、2回目は逆順、のように交互に実行します。端末の温度が上がる影響が片方のアプリにだけ偏らないようにするためです
- 端末ごとに `<out>/<端末名>_<ID>/` を作り、各回の結果 `<app>_run<n>.json` とログ `<app>_run<n>.log`（Androidは `flutter drive`、iOSは `devicectl` の出力）を保存します。iOSのビルドログは `<out>/<app>_ios_build.log` です
- `<out>/summary.md` に、端末ごとの比較表（各回の中央値をさらに中央値でまとめたもの）・各回の中央値の一覧・失敗した回を書きます。同じ内容をコンソールにも出力します
- 全回で結果が取れれば終了コード0、失敗した回があれば1、端末が見つからない、またはiOS実機に `--mode debug` を指定した場合は2

エミュレータやシミュレータはprofileモードに対応していないので、`--emulators --mode debug --iteration-scale 0.1` のように動作確認にだけ使えます。

### flutter drive を1回ずつ実行する（Android）

```sh
cd apps/native_interop
flutter drive --profile --driver=test_driver/integration_test.dart \
  --target=integration_test/benchmark_test.dart -d <device-id>
# → build/benchmark_native_interop.json

cd ../method_channel
flutter drive --profile --driver=test_driver/integration_test.dart \
  --target=integration_test/benchmark_test.dart -d <device-id>
# → build/benchmark_method_channel.json
```

コンソールにもMarkdownの表と `BENCHMARK_JSON {...}` の1行が出力されます。

### アプリの画面

`flutter run --profile` で起動し、AppBarの速度計アイコンからベンチマーク画面を開いて「計測を開始」を押します。結果の表を表示し、「JSONをコピー」「Markdownをコピー」で結果を取り出せます。

### 比較表を作る

```sh
cd packages/interop_shared
dart run bin/compare_benchmarks.dart \
  ../../apps/method_channel/build/benchmark_method_channel.json \
  ../../apps/native_interop/build/benchmark_native_interop.json
```

1つ目のファイルを基準に、各ケースの中央値（括弧内はp95）と比率（B/A。1未満なら基準より速い）を表にします。画面からコピーしたJSONもそのまま渡せます。

## 計測時の注意

- 端末の発熱やバックグラウンド処理で数値がぶれます。他のアプリを閉じて、各アプリを交互に2〜3回計測し、傾向が一致するか確認してください（自動計測は交互の繰り返しを行い、`summary.md` の「各回の結果」で各回のばらつきを確認できます）。
- Android（JNI）とiOS（FFI）は仕組みが違うので、OSごとに別々に比較してください。
- 各ケースの時間にはSharedPreferences / UserDefaultsの読み書きの時間も含まれます。
