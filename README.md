# Pigeon Native Interop / Platform Channel sample

[alpha2048/kmm_flutter_sample](https://github.com/alpha2048/kmm_flutter_sample) の保存・取得サンプルを、Pigeonの2つの方式で再現したAndroid / iOSアプリです。KMPは使わず、KotlinとSwiftでネイティブ処理を実装します。2つのアプリはpub workspaceで管理しています。

| アプリ | Pigeon | 呼出し方式 |
| --- | --- | --- |
| `apps/native_interop` | 30.0.0 | Native Interop（Kotlin JNI / Swift FFI） |
| `apps/method_channel` | 28.1.0 | Platform Channel（`BasicMessageChannel`） |

28.1.0はNative Interopが入る前（29.0.0で導入）の最終版です。28.0.0以降は `@async` のHostApiがKotlin `suspend` / Swift `async` になるので、ネイティブ実装は両アプリで同じ形にしています。違うのはPigeonの呼出し方式だけです。

## 性能比較の結果

`getGreeting`・`saveDataSync`・`saveDataAsync` を実機で呼び出した時間（3回の中央値）です。iOSの `saveDataAsync` を除いて、Native Interopの方が速くなりました。

| API | iOS（iPhone SE 第2世代） | Android（Pixel 6a） |
| --- | --- | --- |
| `getGreeting` | 89.2µs → 5.79µs（約15倍速い） | 92.8µs → 6.31µs（約15倍速い） |
| `saveDataSync` | 50.6µs → 2.67µs（約19倍速い） | 114µs → 16.4µs（約7倍速い） |
| `saveDataAsync` | 177µs → 214µs（約1.2倍遅い） | 686µs → 54.2µs（約13倍速い） |

左がPlatform Channel（Pigeon 28.1.0）、右がNative Interop（Pigeon 30.0.0）です。計測の方法・条件・考察と、自動計測の手順は [docs/benchmark.md](docs/benchmark.md) にあります。

## 構成

```
pubspec.yaml               # workspaceルート
apps/
  native_interop/          # Pigeon 30（JNI / FFI）
  method_channel/          # Pigeon 28.1.0（Platform Channel）
packages/
  interop_shared/          # 共通の画面（5ボタン）、ベンチマークの計測・画面・比較スクリプト
tools/
  pigeon_v28/              # Pigeon 28.1.0のコード生成用（workspace外）
docs/
  benchmark.md             # 性能比較の結果・計測方法・実行手順
  implementation_plan.md   # 旧Pigeon版・性能比較・workspace化の計画と経緯
```

- `packages/interop_shared`: 画面・保存・Toast表示。各アプリは生成されたPigeon APIを `GreetingClient` に包んで渡す
- `apps/*/pigeons/greeting.dart`: `getGreeting`・同期/非同期保存の契約
- `apps/*/lib/main.dart`: 各Pigeon APIを `GreetingClient` に合わせるアダプタ
- `packages/interop_shared/lib/benchmark.dart`: ベンチマークの計測・画面
- `packages/interop_shared/bin/run_benchmarks.dart`: 実機での自動計測（両アプリを交互に実行し、集計する）
- `packages/interop_shared/bin/compare_benchmarks.dart`: 2つの結果のJSONから比較表を作る
- `apps/*/lib/benchmark_main.dart`: 起動するとすぐ計測し、結果をアプリ内に保存するエントリポイント（iOS実機の自動計測で使う）
- `apps/*/android/.../MainActivity.kt`: Kotlinの `GreetingApiImpl` とエンジン登録
- `apps/*/ios/Runner/AppDelegate.swift`: Swiftの `GreetingApiImpl`。API実装とFlutterPluginの登録・解除を兼任
- `apps/native_interop/lib/generated/`: Pigeon / JNIgen / FFIgenの生成コード
- `apps/native_interop/tool/pigeon/`: Pigeonが生成するJNI / FFI生成用スクリプト
- `apps/method_channel/lib/generated/`: Pigeon 28の生成コード

2つのアプリは同じ端末に並べてインストールできるよう、applicationId（`com.example.pigeon_native_interop_sample` / `com.example.pigeon_method_channel_sample`）とBundle ID（`com.example.pigeonNativeInteropSample` / `com.example.pigeonMethodChannelSample`）を分けています。Androidのビルド構成（AGP 8.11.1 / Kotlin 2.2.20 / Gradle 8.14）も両アプリで揃えています。

## 機能

- 「Flutterで保存」: 現在日時をSharedPreferencesに保存し、Toastで表示
- 「ネイティブで読出し」: ネイティブ側で保存値を読み、OS情報とともにToastで表示
- 「Flutterで読出し」: Flutter側で保存値を読み、Toastで表示
- 「ネイティブで保存（同期）」: 同期のPigeon APIで現在日時を保存
- 「ネイティブで保存（非同期）」: `@async` のPigeon APIで現在日時を保存

Flutter・ネイティブのどちらも同じ保存先を使います。キーはFlutter側が `savedData`、ネイティブ側が `flutter.savedData` で、値は `保存日: ISO8601日時` です。ネイティブの読出し結果は `Hello, {OS名とバージョン}! with data: {保存値}` となります（Androidのバージョン部分はAPIレベル）。未保存時はAndroidが「データなし」、iOSが空文字を返します。

legacy `SharedPreferences` を使用し、Androidの `FlutterSharedPreferences` とiOSの `UserDefaults.standard` の `flutter.savedData` を読み書きします。AndroidでDataStoreを使う `SharedPreferencesAsync` とは保存先が異なります。

ネイティブ保存後のFlutter読出しでは `SharedPreferences.reload()` を呼びます。ネイティブからの変更はDart側のキャッシュに自動反映されないためです。Flutter側の未保存表示は「データなし」です。

## 同期・非同期の違い

`pigeons/greeting.dart` で保存APIを定義します。日時文字列はFlutter側で作り、ネイティブ側が同じキーへ保存します。

```dart
void saveDataSync(String value);

@async
void saveDataAsync(String value);
```

| API | Android | iOS |
| --- | --- | --- |
| `saveDataSync` | 呼出しスレッドで `SharedPreferences.commit()` | 呼出しスレッドで `UserDefaults.set` |
| `saveDataAsync` | `suspend` 関数から `withContext(Dispatchers.IO)` で保存 | `async` 関数から `Task.detached` で保存し、完了を `await` |

このサンプルはルートisolateから呼ぶので、`saveDataSync` のネイティブ処理はどちらの方式でもメインスレッドで動きます。違うのは呼び出し方です。Native InteropではDartから呼び出したスレッドでそのままネイティブ処理が動きます。Platform Channelでは呼出しがメッセージとしてプラットフォーム側のハンドラに渡され、Dartは返信を非同期に待ちます。

Androidの `saveDataAsync` が別スレッドに移るのはPlatform Channel版だけです。Native Interop版（jni 1.1.2）では、呼出し元のコルーチンが最初から `Dispatchers.IO` のコンテキストを持つため、`withContext(Dispatchers.IO)` でもスレッドが切り替わらず、呼び出したスレッドで保存します。

Dartの `GreetingApi` は両メソッドとも `Future<void>` を返しますが、`saveDataSync` のネイティブ処理が非同期になるわけではありません。Native Interop版で生成される `GreetingApiForNativeInterop` では同期版が `void`、非同期版が `Future<void>` です。単にDart側で `await` を付けることと、Pigeon定義に `@async` を付けることは異なります。

Androidの同期版はディスク書込みの完了まで待つため、UIスレッドで重い処理をする用途には向きません。iOSの `UserDefaults.set` はメモリ上の値を更新し、ディスクへの反映はOSが行います。同期・非同期どちらもiOSでディスクへの永続化完了を保証する例ではありません。

「ネイティブで保存（同期）」または「ネイティブで保存（非同期）」の完了Toastを見てから「Flutterで読出し」を押すと、同じ日時を読めます。「Flutterで保存」→「ネイティブで読出し」では逆方向の読出しを確認できます。短い保存処理なので、同期・非同期の差が画面上の待ち時間として見えるとは限りません。

## 開発環境

- Flutter 3.47.9-stable / Dart 3.13.7（`mise.toml`。`mise install` で導入）
- Pigeon 30.0.0（`apps/native_interop`）/ 28.1.0（`tools/pigeon_v28`）
- Android SDK / JDK
- iOSのビルド・FFI生成にはmacOS / Xcode / CocoaPods

## 起動

依存はworkspaceルートで1回取得します。`pubspec.lock` もworkspace全体で1つです（コード生成用の `tools/pigeon_v28` は別）。

```sh
flutter pub get
flutter devices
(cd apps/native_interop && flutter run -d <device-id>)
(cd apps/method_channel && flutter run -d <device-id>)
```

VS CodeではFlutter SDKを選択し、実行構成（Native Interop / Method Channel、それぞれdebugとprofile）を選んでF5で起動します。実機のiOSアプリに署名する場合は、XcodeのSigning & CapabilitiesでTeamを設定してください。Bundle IDが使えないと表示されたら、一意な値に変えてください。

性能を計測するときは、実機をつないでリポジトリのルートで次を実行します。両アプリを交互に3回ずつ計測し、`benchmark_results/<日時>/summary.md` に比較表を書きます。オプションと準備は [docs/benchmark.md](docs/benchmark.md#自動計測) にあります。

```sh
dart run packages/interop_shared/bin/run_benchmarks.dart
```

## コード生成

生成済みのDart・Kotlin・Swiftコードを同梱しています。

### apps/native_interop（Pigeon 30）

非同期Swift APIのために生成される `ios/Runner_objc_gen/Greeting.g.m` もXcodeのビルド対象に含めています。

```sh
cd apps/native_interop
flutter build apk --config-only
(cd android && ./gradlew :app:compileReleaseKotlin -x :app:compileFlutterBuildRelease)
dart run pigeon --input pigeons/greeting.dart
```

JNIgenはコンパイル済みKotlinクラスを解析します。先に `compileReleaseKotlin` を実行し、生成前のDartコードを必要とするFlutterビルドはこの段階では除外します。API定義を変更した場合は、まずPigeonを実行し、生成されたKotlinに実装を合わせてから再コンパイル・再生成してください。最初のPigeon実行は古いKotlinクラスとの不一致でJNI生成が失敗する場合があります。その場合も、出力されたKotlinに実装を合わせて上記のコンパイル・再生成を行います。FFI（Swift）の生成はmacOSでのみ実行されます。

JNIgenの実行には環境変数 `ANDROID_HOME`（または `ANDROID_SDK_ROOT`）が必要です。設定されていないと、Pigeon 30.0.0はエラーを出さずにJNIgenをスキップします。

### apps/method_channel（Pigeon 28.1.0）

pub workspaceは全メンバーの依存を1つに解決するため、Pigeon 30と28.1.0を同じworkspaceに同居させられません。Pigeon 28の生成コードは実行時にpigeonパッケージを使わないので、`apps/method_channel` はpigeonに依存せず、workspace外の `tools/pigeon_v28` から生成します。

```sh
cd tools/pigeon_v28
dart pub get
dart run bin/generate.dart
```

## テスト

```sh
(cd packages/interop_shared && flutter test)
(cd apps/native_interop && flutter analyze --no-fatal-warnings && flutter test)
(cd apps/method_channel && flutter analyze && flutter test)
(cd apps/native_interop && flutter test integration_test/greeting_test.dart -d <device-id>)
(cd apps/method_channel && flutter test integration_test/greeting_test.dart -d <device-id>)
```

- `packages/interop_shared/test/`: 5ボタンの保存・読出し・エラーToast、ベンチマークの統計・計測・レポート・画面をフェイクで検証
- `apps/*/test/`: 各アプリの起動確認
- `apps/*/integration_test/greeting_test.dart`: 実際のJNI / FFI / Platform Channelによる両方向の読出し・同期/非同期保存・キャッシュ更新テスト
- `apps/*/integration_test/benchmark_test.dart`: Androidでの性能計測（`flutter drive --profile` で実行）
- `packages/interop_shared/test/benchmark_cli_test.dart`: 自動計測スクリプトの端末検出・実行順・集計を、偽の `flutter` / `xcrun` で検証

Pigeon 30.0.0の生成コードには未使用ヘルパーなどの解析警告があります。`--no-fatal-warnings` はこれらの警告で非ゼロ終了するのを避ける指定です。

## エンジンへの登録

- Native Interop（Pigeon 30）: `register/unregister` にエンジンを指定します。Androidは `configureFlutterEngine/cleanUpFlutterEngine`、iOSは `registrar.publish(instance)` と `detachFromEngine(for:)` で登録を管理します。
- Platform Channel（Pigeon 28）: Androidは `GreetingApi.setUp`、iOSは `GreetingApiSetup.setUp` に `BinaryMessenger` と実装を渡して登録し、実装の代わりに `null`（Swiftは `nil`）を渡して解除します。タイミングはNative Interop版と同じです。

どちらもiOSはUISceneに対応し、`didInitializeImplicitFlutterEngine` でプラグインを登録します。

## 注意点

- Native InteropはPreviewです。同期呼出しは実行スレッドをブロックするため、長時間かかる処理をUI側から同期で呼ばないでください。Android（jni 1.1.2）では `@async` と `withContext(Dispatchers.IO)` を使っても呼び出したスレッドで動くので、同じ注意が必要です。
- `objective_c` はPigeon 30の公式サンプルと同じ `>=9.6.2 <9.6.3` を指定しています。9.6.3のiOSシミュレータ上の不具合を避けるための上限です。
- AndroidのGradle / AGP / Kotlinには、将来のFlutterサポート終了予告が表示されます。比較の条件を揃えるため、`apps/method_channel` も同じバージョンにしています。
- 複数エンジンの破棄・ルーティングはこのサンプルのテストには含みません。

## 参考資料

- [Pigeon 30.0.0 changelog](https://pub.dev/packages/pigeon/versions/30.0.0/changelog)
- [Native Interop Guide](https://github.com/flutter/packages/blob/pigeon-v30.0.0/packages/pigeon/native_interop_guide.md)
- [Migration Guide](https://github.com/flutter/packages/blob/pigeon-v30.0.0/packages/pigeon/native_interop_migration_guide.md)
- [Pigeon 28.1.0](https://pub.dev/packages/pigeon/versions/28.1.0)
- [pub workspaces](https://dart.dev/tools/pub/workspaces)
